import Foundation
import ScriptedWidgetRuntime
import Testing

@Suite("Scripted widget install")
struct InstallerTests {
    @Test func installsAFolderUnderTheManifestId() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let source = try SampleWidget.makePackage(manifest: SampleWidget.manifest(), script: script, in: root)
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        let installed = try ScriptedWidgetInstaller.install(from: source, into: widgets)
        #expect(installed.id == "com.example.test")
        #expect(installed.directory.lastPathComponent == "com.example.test")
        #expect(FileManager.default.fileExists(atPath: installed.scriptURL.path))
    }

    @Test func inspectsAFolderWithoutCopyingIt() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let source = try SampleWidget.makePackage(manifest: SampleWidget.manifest(), script: script, in: root)
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        let inspection = try ScriptedWidgetInstaller.inspect(source, into: widgets)
        #expect(inspection.manifest.name == "Test")
        #expect(!inspection.replacesExisting)
        #expect(!FileManager.default.fileExists(atPath: widgets.appendingPathComponent("com.example.test").path))
    }

    @Test func installsAZipOfThePackageContents() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        let zip = root.appendingPathComponent("widget.zip")
        try StoredZip.archive([
            "manifest.json": Data(SampleWidget.manifest().utf8),
            "main.js": Data(script.utf8),
        ]).write(to: zip)
        let installed = try ScriptedWidgetInstaller.install(from: zip, into: widgets)
        #expect(installed.script == script)
    }

    @Test func installsAZipWrappedInOneFolder() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        let zip = root.appendingPathComponent("widget.zip")
        try StoredZip.archive([
            "hello/manifest.json": Data(SampleWidget.manifest(id: "com.example.hello").utf8),
            "hello/main.js": Data(script.utf8),
        ]).write(to: zip)
        let installed = try ScriptedWidgetInstaller.install(from: zip, into: widgets)
        #expect(installed.directory.lastPathComponent == "com.example.hello")
        #expect(installed.script == script)
    }

    @Test func rejectsAZipThatEscapesBeforeWritingIt() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        for name in ["../evil.txt", "hello/../../evil.txt", "/tmp/evil.txt", "..\\evil.txt"] {
            let zip = root.appendingPathComponent("widget.zip")
            try StoredZip.archive([
                name: Data("no".utf8),
                "manifest.json": Data(SampleWidget.manifest().utf8),
                "main.js": Data(script.utf8),
            ]).write(to: zip)
            #expect(throws: ScriptedWidgetError.self) {
                try ScriptedWidgetInstaller.install(from: zip, into: widgets)
            }
        }
        #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("evil.txt").path))
        #expect(!FileManager.default.fileExists(atPath: widgets.appendingPathComponent("com.example.test").path))
    }

    @Test func rejectsAnArchiveOverTheCap() throws {
        var limits = ScriptedWidgetLimits()
        limits.maxPackageBytes = 16
        let root = try SampleWidget.makeTemporaryDirectory()
        let zip = root.appendingPathComponent("widget.zip")
        let archive = StoredZip.archive(["blob": Data(repeating: 1, count: 32)])
        try archive.write(to: zip)
        #expect(archive.count > limits.maxPackageBytes)
        #expect(
            throws: ScriptedWidgetError.installFailed(
                "The archive is \(archive.count) bytes; the most a widget may be is 16.")
        ) {
            try ScriptedWidgetInstaller.install(
                from: zip, into: root.appendingPathComponent("Widgets"), limits: limits)
        }
    }

    @Test func replacingKeepsTheStorageFileAndDropsTheOldFolder() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        let first = try SampleWidget.makePackage(
            named: "old-name", manifest: SampleWidget.manifest(), script: script, in: root)
        try FileManager.default.createDirectory(at: widgets, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: first, to: widgets.appendingPathComponent("old-name"))
        let storageURL = ScriptedWidgetStorage.fileURL(
            beside: widgets.appendingPathComponent("com.example.test"), id: "com.example.test")
        let storage = try ScriptedWidgetStorage(fileURL: storageURL)
        try storage.set("count", value: .number(4))

        let replacement = "function render() { return { elements: [], refresh: 9 }; }"
        let second = try SampleWidget.makePackage(
            named: "newer", manifest: SampleWidget.manifest(), script: replacement, in: root)
        let installed = try ScriptedWidgetInstaller.install(from: second, into: widgets)
        #expect(installed.script.contains("refresh: 9"))
        #expect(!FileManager.default.fileExists(atPath: widgets.appendingPathComponent("old-name").path))
        let kept = try ScriptedWidgetStorage(fileURL: storageURL)
        #expect(kept.get("count") == .number(4))
        let inspection = try ScriptedWidgetInstaller.inspect(second, into: widgets)
        #expect(inspection.replacing?.name == "Test")
    }

    /// `com.Example.test` is the same folder and storage file as `com.example.test` on most Macs.
    @Test func refusesAnIdThatDiffersOnlyInCapitals() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        let first = try SampleWidget.makePackage(manifest: SampleWidget.manifest(), script: script, in: root)
        let installed = try ScriptedWidgetInstaller.install(from: first, into: widgets)
        let impostor = try SampleWidget.makePackage(
            named: "impostor", manifest: SampleWidget.manifest(id: "com.Example.test"), script: "// other", in: root)
        let refusal = ScriptedWidgetError.installFailed(
            "com.Example.test differs only in capitals from com.example.test, which is already in the Widgets folder.")
        #expect(throws: refusal) { try ScriptedWidgetInstaller.inspect(impostor, into: widgets) }
        #expect(throws: refusal) { try ScriptedWidgetInstaller.install(from: impostor, into: widgets) }
        #expect(try ScriptedWidgetPackage.load(from: installed.directory).script == script)

        // Saved data left behind by a folder that was deleted by hand counts too.
        try FileManager.default.removeItem(at: installed.directory)
        try Data("{}".utf8).write(to: widgets.appendingPathComponent("com.example.test.storage.json"))
        #expect(throws: refusal) { try ScriptedWidgetInstaller.install(from: impostor, into: widgets) }
        #expect(try ScriptedWidgetInstaller.install(from: first, into: widgets).script == script)
    }

    @Test func foldersWhoseIdsDifferOnlyInCapitalsAreAProblem() throws {
        let widgets = try SampleWidget.makeTemporaryDirectory()
        for (name, id) in [("a", "com.example.test"), ("b", "com.EXAMPLE.test")] {
            _ = try SampleWidget.makePackage(
                named: name, manifest: SampleWidget.manifest(id: id), script: script, in: widgets)
        }
        let result = ScriptedWidgetPackage.scan(widgets)
        #expect(result.packages.map(\.id) == ["com.example.test"])
        #expect(result.problems.map(\.folderName) == ["b"])
    }

    @Test func removeDeletesTheFolderAndTheStorageFile() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        let source = try SampleWidget.makePackage(manifest: SampleWidget.manifest(), script: script, in: root)
        let installed = try ScriptedWidgetInstaller.install(from: source, into: widgets)
        let storageURL = ScriptedWidgetStorage.fileURL(beside: installed.directory, id: installed.id)
        try Data("{}".utf8).write(to: storageURL)
        try ScriptedWidgetInstaller.remove(installed.directory, id: installed.id, from: widgets)
        #expect(!FileManager.default.fileExists(atPath: installed.directory.path))
        #expect(!FileManager.default.fileExists(atPath: storageURL.path))
    }

    @Test func aSymlinkOutOfThePackageFailsTheLoad() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let source = try SampleWidget.makePackage(manifest: SampleWidget.manifest(), script: script, in: root)
        let outside = root.appendingPathComponent("secret.txt")
        try Data("secret".utf8).write(to: outside)
        try FileManager.default.createSymbolicLink(
            at: source.appendingPathComponent("note"), withDestinationURL: outside)
        #expect(throws: ScriptedWidgetError.self) {
            try ScriptedWidgetPackage.load(from: source)
        }
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        #expect(throws: ScriptedWidgetError.self) {
            try ScriptedWidgetInstaller.install(from: source, into: widgets)
        }
        #expect(!FileManager.default.fileExists(atPath: widgets.appendingPathComponent("com.example.test").path))
    }

    @Test func hiddenFilesAreCheckedToo() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        let outside = root.appendingPathComponent("secret.txt")
        try Data("secret".utf8).write(to: outside)
        let linked = try SampleWidget.makePackage(
            named: "linked", manifest: SampleWidget.manifest(), script: script, in: root)
        try FileManager.default.createSymbolicLink(
            at: linked.appendingPathComponent(".note"), withDestinationURL: outside)
        #expect(throws: ScriptedWidgetError.unreadableFile(".note", reason: "it points outside the widget")) {
            try ScriptedWidgetInstaller.install(from: linked, into: widgets)
        }

        var limits = ScriptedWidgetLimits()
        limits.maxPackageBytes = 1000
        let big = try SampleWidget.makePackage(
            named: "big", manifest: SampleWidget.manifest(), script: script, in: root)
        try Data(repeating: 1, count: 1001).write(to: big.appendingPathComponent(".big"))
        #expect(throws: ScriptedWidgetError.self) {
            try ScriptedWidgetInstaller.install(from: big, into: widgets, limits: limits)
        }
    }

    @Test func rejectsASourceWithoutOneClearPackage() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        let source = root.appendingPathComponent("source", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        let unclear = ScriptedWidgetError.installFailed("The widget needs a manifest.json, or one folder that has one.")
        #expect(throws: unclear) { try ScriptedWidgetInstaller.install(from: source, into: widgets) }

        for name in ["one", "two"] {
            _ = try SampleWidget.makePackage(
                named: name, manifest: SampleWidget.manifest(), script: script, in: source)
        }
        #expect(throws: unclear) { try ScriptedWidgetInstaller.install(from: source, into: widgets) }
        #expect(throws: ScriptedWidgetError.installFailed("Couldn't read missing.zip.")) {
            try ScriptedWidgetInstaller.install(from: root.appendingPathComponent("missing.zip"), into: widgets)
        }
    }

    @Test func rejectsAFolderOverTheCap() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let source = try SampleWidget.makePackage(manifest: SampleWidget.manifest(), script: script, in: root)
        var limits = ScriptedWidgetLimits()
        limits.maxPackageBytes = 1000
        try Data(repeating: 1, count: 1001).write(to: source.appendingPathComponent("big.png"))
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        #expect(throws: ScriptedWidgetError.self) {
            try ScriptedWidgetInstaller.install(from: source, into: widgets, limits: limits)
        }
        #expect(!FileManager.default.fileExists(atPath: widgets.appendingPathComponent("com.example.test").path))
    }

    @Test func aBadUpdateKeepsTheInstalledWidget() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        let good = try SampleWidget.makePackage(manifest: SampleWidget.manifest(), script: script, in: root)
        let installed = try ScriptedWidgetInstaller.install(from: good, into: widgets)
        let bad = try SampleWidget.makePackage(named: "bad", manifest: "{}", script: script, in: root)
        #expect(throws: ScriptedWidgetError.self) { try ScriptedWidgetInstaller.install(from: bad, into: widgets) }
        #expect(try ScriptedWidgetPackage.load(from: installed.directory).script == script)
    }

    @Test func installsOnlyWhatWasApproved() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        let source = try SampleWidget.makePackage(manifest: SampleWidget.manifest(), script: script, in: root)
        let approved = try ScriptedWidgetInstaller.inspect(source, into: widgets).manifest
        let manifest = source.appendingPathComponent("manifest.json")
        let original = try Data(contentsOf: manifest)
        try Data(SampleWidget.manifest(id: "com.example.other").utf8).write(to: manifest)
        #expect(
            throws: ScriptedWidgetError.installFailed("The widget changed while you were looking at it. Add it again.")
        ) { try ScriptedWidgetInstaller.install(from: source, into: widgets, approved: approved) }
        #expect(!FileManager.default.fileExists(atPath: widgets.path))
        try original.write(to: manifest)
        #expect(
            try ScriptedWidgetInstaller.install(from: source, into: widgets, approved: approved).manifest == approved)
    }

    @Test func reinstallingFromItsOwnFolderKeepsIt() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        let source = try SampleWidget.makePackage(manifest: SampleWidget.manifest(), script: script, in: root)
        let installed = try ScriptedWidgetInstaller.install(from: source, into: widgets)
        let again = try ScriptedWidgetInstaller.install(from: installed.directory, into: widgets)
        #expect(again.script == script)
        #expect(FileManager.default.fileExists(atPath: again.scriptURL.path))
    }

    @Test func explainsWhenTheWidgetsFolderCannotBeMade() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let widgets = root.appendingPathComponent("Widgets")
        try Data("in the way".utf8).write(to: widgets)
        let source = try SampleWidget.makePackage(manifest: SampleWidget.manifest(), script: script, in: root)
        #expect(throws: ScriptedWidgetError.installFailed("Couldn't create the Widgets folder.")) {
            try ScriptedWidgetInstaller.install(from: source, into: widgets)
        }
        #expect(try Data(contentsOf: widgets) == Data("in the way".utf8))
    }

    @Test func recoversFromAnInstallThatWasInterrupted() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        let leftover = widgets.appendingPathComponent(".com.example.test.installing", isDirectory: true)
        try FileManager.default.createDirectory(at: leftover, withIntermediateDirectories: true)
        try Data("old".utf8).write(to: leftover.appendingPathComponent("stale.txt"))
        let source = try SampleWidget.makePackage(manifest: SampleWidget.manifest(), script: script, in: root)
        let installed = try ScriptedWidgetInstaller.install(from: source, into: widgets)
        #expect(!FileManager.default.fileExists(atPath: leftover.path))
        #expect(
            !FileManager.default.fileExists(atPath: installed.directory.appendingPathComponent("stale.txt").path))
    }

    @Test func removeRefusesAFolderOutsideTheWidgetsFolder() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        let widgets = root.appendingPathComponent("Widgets", isDirectory: true)
        let outside = root.appendingPathComponent("Documents", isDirectory: true)
        for directory in [widgets, outside] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            #expect(throws: ScriptedWidgetError.installFailed("That widget isn't in the Widgets folder.")) {
                try ScriptedWidgetInstaller.remove(directory, id: "com.example.test", from: widgets)
            }
            #expect(FileManager.default.fileExists(atPath: directory.path))
        }
    }

    #if os(macOS)
        @Test func installsADeflatedZip() throws {
            let root = try SampleWidget.makeTemporaryDirectory()
            let source = try SampleWidget.makePackage(manifest: SampleWidget.manifest(), script: script, in: root)
            let zip = root.appendingPathComponent("widget.zip")
            let zipTool = Process()
            zipTool.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
            zipTool.currentDirectoryURL = root
            zipTool.arguments = ["-r", zip.path, source.lastPathComponent]
            try zipTool.run()
            zipTool.waitUntilExit()
            #expect(zipTool.terminationStatus == 0)
            let installed = try ScriptedWidgetInstaller.install(
                from: zip, into: root.appendingPathComponent("Widgets", isDirectory: true))
            #expect(installed.script == script)
        }
    #endif

    private let script = "function render() { return { elements: [] }; }"
}

@Suite("Scripted diagnostic log")
struct DiagnosticLogTests {
    @Test func dropsTheOldestLinePastTheCap() {
        var log = ScriptedDiagnosticLog()
        for index in 0 ..< (ScriptedDiagnosticLog.capacity + 3) {
            log.record("line \(index)")
        }
        #expect(log.entries.count == ScriptedDiagnosticLog.capacity)
        #expect(log.entries.first?.message == "line 3")
        #expect(log.entries.last?.message == "line \(ScriptedDiagnosticLog.capacity + 2)")
    }
}
