import DockCore
import Foundation
import Testing

@testable import DockShell

/// What a folder's popover shows, on real temporary folders.
@MainActor
@Suite("Folder browser")
struct FolderBrowserModelTests {
    private let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("opendock-tests-\(UUID().uuidString)", isDirectory: true)
    private var sub: URL { root.appendingPathComponent("sub", isDirectory: true) }

    init() throws {
        try FileManager.default.createDirectory(
            at: root.appendingPathComponent("sub", isDirectory: true), withIntermediateDirectories: true)
        try write("a", modified: 100)
        try write("b", modified: 200)
        try Data().write(to: sub.appendingPathComponent("inner"))
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 50)], ofItemAtPath: sub.path)
    }

    private func write(_ name: String, modified: TimeInterval) throws {
        let file = root.appendingPathComponent(name)
        try Data().write(to: file)
        try FileManager.default.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: modified)], ofItemAtPath: file.path)
    }

    private func names(_ model: FolderBrowserModel) -> [String]? {
        model.contents?.entries.map(\.url.lastPathComponent)
    }

    /// Waits for `condition`, which a load or a folder event makes true.
    private func eventually(_ condition: () -> Bool) async -> Bool {
        for _ in 0 ..< 1000 {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }

    @Test func browsesIntoAFolderAndBack() async {
        let model = FolderBrowserModel(root: root, sortOrder: .name)
        #expect(model.contents == nil)
        model.start()
        defer { model.stop() }
        #expect(await eventually { names(model) == ["a", "b", "sub"] })
        #expect(!model.canGoBack)

        model.browse(into: sub)
        #expect(model.folder == sub)
        #expect(model.canGoBack)
        #expect(model.contents == nil, "the old folder's files don't stay under the new title")
        #expect(await eventually { names(model) == ["inner"] })

        model.goBack()
        #expect(model.folder == root)
        #expect(await eventually { names(model) == ["a", "b", "sub"] })
        model.goBack()
        #expect(model.folder == root, "there's nowhere further back")
    }

    @Test func changingTheOrderSortsAgain() async {
        let model = FolderBrowserModel(root: root, sortOrder: .name)
        model.start()
        defer { model.stop() }
        #expect(await eventually { model.contents != nil })
        model.sort(by: .dateModified)
        #expect(model.sortOrder == .dateModified)
        #expect(await eventually { names(model) == ["b", "a", "sub"] })
    }

    @Test func aFolderThatIsGoneFails() async {
        let model = FolderBrowserModel(root: root, sortOrder: .name)
        model.start()
        defer { model.stop() }
        model.browse(into: root.appendingPathComponent("missing", isDirectory: true))
        #expect(await eventually { model.failed })
        #expect(model.contents == nil)
        model.goBack()
        #expect(!model.failed)
        #expect(await eventually { model.contents != nil })
    }

    @Test func aNewFileAppears() async throws {
        let model = FolderBrowserModel(root: root, sortOrder: .name)
        model.start()
        defer { model.stop() }
        #expect(await eventually { model.contents != nil })
        try write("c", modified: 300)
        #expect(await eventually { names(model) == ["a", "b", "c", "sub"] })
    }
}
