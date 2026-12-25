import Foundation
import Observation
import Testing

@testable import DockCore

/// Set from an observation's `onChange`, which runs synchronously during the mutation.
private final class ChangeFlag: @unchecked Sendable {
    var isSet = false
}

@Suite("Welcome window")
@MainActor
struct WelcomeTests {
    private func temporaryStorage() -> DockStorage {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("opendock-tests-\(UUID().uuidString)", isDirectory: true)
        return DockStorage(fileURL: dir.appendingPathComponent("dock.json"))
    }

    private func write(_ data: Data, to storage: DockStorage) throws {
        try FileManager.default.createDirectory(
            at: storage.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: storage.fileURL)
    }

    @Test func freshInstallNeedsWelcome() throws {
        let storage = temporaryStorage()
        let store = DockStore.load(from: storage)
        #expect(store.needsWelcome)
        #expect(try !storage.load().hasSeenWelcome)
    }

    @Test func freshInstallStillNeedsWelcomeUntilItIsSeen() {
        let storage = temporaryStorage()
        _ = DockStore.load(from: storage)
        #expect(DockStore.load(from: storage).needsWelcome)
    }

    @Test func seenWelcomeIsPersisted() {
        let storage = temporaryStorage()
        let store = DockStore.load(from: storage)
        store.markWelcomeSeen()
        #expect(!store.needsWelcome)
        store.saveNow()
        #expect(!DockStore.load(from: storage).needsWelcome)
    }

    /// The dock holds widgets' permission prompts while `needsWelcome` is true, and lets them
    /// ask once it observes the change.
    @Test func seeingTheWelcomeNotifiesObservers() {
        let store = DockStore.load(from: temporaryStorage())
        let changed = ChangeFlag()
        let needsWelcome = withObservationTracking {
            store.needsWelcome
        } onChange: {
            changed.isSet = true
        }
        #expect(needsWelcome)

        store.markWelcomeSeen()
        #expect(changed.isSet)
        #expect(!store.needsWelcome)
    }

    @Test func existingFileFromBeforeTheWelcomeWindowDoesNotNeedIt() throws {
        let storage = temporaryStorage()
        var json = try #require(
            JSONSerialization.jsonObject(with: DockStorage.encode(.firstRun())) as? [String: Any])
        json["hasSeenWelcome"] = nil
        try write(JSONSerialization.data(withJSONObject: json), to: storage)

        #expect(!DockStore.load(from: storage).needsWelcome)
    }

    @Test func existingFileThatSawTheWelcomeDoesNotNeedIt() throws {
        let storage = temporaryStorage()
        try write(DockStorage.encode(.firstRun()), to: storage)
        #expect(!DockStore.load(from: storage).needsWelcome)
    }

    @Test func unreadableFileDoesNotNeedWelcome() throws {
        let storage = temporaryStorage()
        try write(Data("not json".utf8), to: storage)
        #expect(!DockStore.load(from: storage).needsWelcome)
    }

    @Test func flagDecodesTolerantly() throws {
        var json = try #require(
            JSONSerialization.jsonObject(with: DockStorage.encode(.firstRun())) as? [String: Any])
        json["hasSeenWelcome"] = "no"
        #expect(try DockStorage.decode(JSONSerialization.data(withJSONObject: json)).hasSeenWelcome)

        var unseen = DockDocument.firstRun()
        unseen.hasSeenWelcome = false
        #expect(try !DockStorage.decode(DockStorage.encode(unseen)).hasSeenWelcome)
    }

    @Test func resetKeepsTheFlag() {
        let store = DockStore.load(from: temporaryStorage())
        store.resetToFirstRun()
        #expect(store.needsWelcome)

        store.markWelcomeSeen()
        store.resetToFirstRun()
        #expect(!store.needsWelcome)
    }

    @Test func importKeepsTheFlag() throws {
        var unseen = DockDocument.firstRun()
        unseen.hasSeenWelcome = false

        let seenStore = DockStore(storage: temporaryStorage(), document: .firstRun(), saveDelay: .zero)
        try seenStore.importData(DockStorage.encode(unseen))
        #expect(!seenStore.needsWelcome)

        let freshStore = DockStore.load(from: temporaryStorage())
        try freshStore.importData(DockStorage.encode(.firstRun()))
        #expect(freshStore.needsWelcome)
    }
}
