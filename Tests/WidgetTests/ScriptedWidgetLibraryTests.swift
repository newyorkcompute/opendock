import Foundation
import ScriptedWidgetRuntime
import Testing

@testable import ScriptedWidgets

/// The installed scripted widgets, on a temporary Widgets folder.
@MainActor
@Suite("Scripted widget library")
struct ScriptedWidgetLibraryTests {
    private let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("ScriptedWidgetLibraryTests-\(UUID().uuidString)", isDirectory: true)
    private var widgets: URL { root.appendingPathComponent("Widgets", isDirectory: true) }
    private let script = "function render() { return { elements: [] }; }"

    /// Writes a package named `folder` into `parent`, or a broken one when `manifest` is.
    @discardableResult
    private func write(id: String, manifest: String? = nil, as folder: String, in parent: URL) throws -> URL {
        let directory = parent.appendingPathComponent(folder, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let manifest =
            manifest ?? #"{"apiVersion": 1, "id": "\#(id)", "name": "Test", "version": "1.0", "summary": "A test."}"#
        try Data(manifest.utf8).write(to: directory.appendingPathComponent("manifest.json"))
        try Data(script.utf8).write(to: directory.appendingPathComponent("main.js"))
        return directory
    }

    @Test func aMissingFolderIsAnEmptyLibrary() {
        let library = ScriptedWidgetLibrary(directory: widgets)
        #expect(!library.hasLoaded)
        library.loadIfNeeded()
        #expect(library.hasLoaded)
        #expect(library.packages.isEmpty)
        #expect(library.problems.isEmpty)
    }

    @Test func loadsPackagesAndListsTheOnesItCannot() throws {
        try write(id: "com.example.good", as: "com.example.good", in: widgets)
        try write(id: "", manifest: "not json", as: "broken", in: widgets)
        let library = ScriptedWidgetLibrary(directory: widgets)
        library.loadIfNeeded()
        #expect(library.packages.map(\.id) == ["com.example.good"])
        #expect(library.package(for: "com.example.good") != nil)
        #expect(library.package(for: "com.example.other") == nil)
        #expect(library.problems.map(\.folderName) == ["broken"])
    }

    @Test func scansOnlyOnceUntilAskedAgain() throws {
        let library = ScriptedWidgetLibrary(directory: widgets)
        library.loadIfNeeded()
        try write(id: "com.example.late", as: "com.example.late", in: widgets)
        library.loadIfNeeded()
        #expect(library.packages.isEmpty)
        library.reload()
        #expect(library.packages.map(\.id) == ["com.example.late"])
    }

    @Test func installsAndRemovesAPackage() throws {
        let source = try write(id: "com.example.test", as: "download", in: root)
        let library = ScriptedWidgetLibrary(directory: widgets)
        #expect(library.inspect(url: source)?.manifest.id == "com.example.test")
        #expect(library.packages.isEmpty, "inspecting doesn't install")

        #expect(library.install(from: source) == "com.example.test")
        let package = try #require(library.package(for: "com.example.test"))
        library.remove(package)
        #expect(library.packages.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: package.directory.path))
        #expect(library.errorLog.entries.isEmpty)
    }

    @Test func aFailedInstallIsLogged() throws {
        let source = try write(id: "", manifest: "{}", as: "download", in: root)
        let library = ScriptedWidgetLibrary(directory: widgets)
        #expect(library.install(from: source) == nil)
        #expect(library.errorLog.entries.count == 1)
        #expect(library.inspect(url: source) == nil)
        #expect(library.errorLog.entries.count == 2)
    }

    @Test func aRepeatedErrorIsLoggedOnceUntilItClears() {
        let library = ScriptedWidgetLibrary(directory: widgets)
        let error = ScriptedWidgetError.missingRenderFunction
        library.report(error, for: "com.example.test")
        library.report(error, for: "com.example.test")
        #expect(library.errors["com.example.test"] == error)
        #expect(library.errorLog.entries.count == 1)

        library.report(nil, for: "com.example.test")
        #expect(library.errors.isEmpty)
        library.report(error, for: "com.example.test")
        #expect(library.errorLog.entries.count == 2)
    }

    @Test func reloadingForgetsErrorsOfRemovedPackages() throws {
        let kept = "com.example.kept"
        let gone = "com.example.gone"
        try write(id: kept, as: kept, in: widgets)
        let directory = try write(id: gone, as: gone, in: widgets)
        let library = ScriptedWidgetLibrary(directory: widgets)
        library.reload()
        library.report(.missingRenderFunction, for: kept)
        library.report(.missingRenderFunction, for: gone)
        try FileManager.default.removeItem(at: directory)
        library.reload()
        #expect(Set(library.errors.keys) == [kept])
    }
}
