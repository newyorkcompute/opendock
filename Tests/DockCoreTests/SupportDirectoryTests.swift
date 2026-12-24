import Foundation
import Testing

@testable import DockCore

@Suite("SupportDirectory")
struct SupportDirectoryTests {
    private let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("opendock-tests-\(UUID().uuidString)", isDirectory: true)

    private func write(_ text: String, to path: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func read(_ path: String) -> String? {
        (try? Data(contentsOf: root.appendingPathComponent(path))).map { String(decoding: $0, as: UTF8.self) }
    }

    private func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: root.appendingPathComponent(path).path)
    }

    private func adopt() { SupportDirectory.adoptLegacyFiles(in: root) }

    @Test func layoutLivesInAFolderNamedByBundleID() {
        #expect(
            DockStorage.default().fileURL.pathComponents.suffix(2) == ["com.newyorkcompute.opendock", "dock.json"])
    }

    @Test func movesEverythingAndRemovesTheOldFolder() throws {
        let files = [
            "dock.json", "dock.json.corrupt-20261224", "apple-dock-backup.json",
            "Widgets/com.example.a/manifest.json", "Widgets/com.example.a.storage.json",
            "Backups/20261224-120000/dock.json",
        ]
        for file in files { try write(file, to: "OpenDock/\(file)") }

        adopt()

        for file in files { #expect(read("com.newyorkcompute.opendock/\(file)") == file) }
        #expect(!exists("OpenDock"))
    }

    @Test func leavesAnotherAppsFiles() throws {
        try write("ours", to: "OpenDock/dock.json")
        try write("theirs", to: "OpenDock/config.json")
        try write("theirs", to: "OpenDock/integrations/usage.json")

        adopt()

        #expect(read("com.newyorkcompute.opendock/dock.json") == "ours")
        #expect(read("OpenDock/config.json") == "theirs")
        #expect(read("OpenDock/integrations/usage.json") == "theirs")
        #expect(!exists("com.newyorkcompute.opendock/config.json"))
    }

    @Test func aFolderWithOnlyAnotherAppsFilesIsLeftAlone() throws {
        try write("theirs", to: "OpenDock/config.json")
        adopt()
        #expect(!exists("com.newyorkcompute.opendock"))
    }

    @Test func newFilesWinAndNothingIsLost() throws {
        try write("old", to: "OpenDock/dock.json")
        try write("new", to: "com.newyorkcompute.opendock/dock.json")
        adopt()
        #expect(read("com.newyorkcompute.opendock/dock.json") == "new")
        #expect(read("OpenDock/dock.json") == "old")
    }

    /// `scripts/install-app.sh` makes the new Backups folder before the app first launches.
    @Test func mergesFoldersOneLevelDeep() throws {
        try write("old", to: "OpenDock/Backups/1/dock.json")
        try write("new", to: "com.newyorkcompute.opendock/Backups/2/dock.json")
        try write("old", to: "OpenDock/Widgets/a/main.js")
        try write("old", to: "OpenDock/Widgets/a/extra.js")
        try write("new", to: "com.newyorkcompute.opendock/Widgets/a/main.js")

        adopt()

        #expect(read("com.newyorkcompute.opendock/Backups/1/dock.json") == "old")
        #expect(read("com.newyorkcompute.opendock/Backups/2/dock.json") == "new")
        #expect(!exists("OpenDock/Backups"))
        #expect(read("com.newyorkcompute.opendock/Widgets/a/main.js") == "new")
        #expect(!exists("com.newyorkcompute.opendock/Widgets/a/extra.js"))
        #expect(read("OpenDock/Widgets/a/main.js") == "old")
    }

    @Test func doesNothingOnAFreshInstallOrASecondLaunch() throws {
        adopt()
        #expect(!exists("com.newyorkcompute.opendock"))

        try write("ours", to: "OpenDock/dock.json")
        adopt()
        adopt()
        #expect(read("com.newyorkcompute.opendock/dock.json") == "ours")
    }
}
