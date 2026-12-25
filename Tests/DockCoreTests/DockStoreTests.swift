import Foundation
import Testing

@testable import DockCore

/// What `DockStore` writes, and what it does when reading or writing goes wrong. The rules for
/// profiles, the Trash, and Focus modes have suites of their own.
@MainActor
@Suite("DockStore editing and saving")
struct DockStoreEditingTests {
    private let safari = URL(fileURLWithPath: "/Applications/Safari.app")
    private let mail = URL(fileURLWithPath: "/Applications/Mail.app")
    private let downloads = URL(fileURLWithPath: "/Users/me/Downloads")

    private func temporaryStorage() -> DockStorage {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("opendock-tests-\(UUID().uuidString)", isDirectory: true)
        return DockStorage(fileURL: dir.appendingPathComponent("dock.json"))
    }

    private func store(_ items: [DockItem] = [], in storage: DockStorage? = nil) -> DockStore {
        let profile = DockProfile(name: "Test", items: items)
        let document = DockDocument(profiles: [profile], activeProfileID: profile.id)
        return DockStore(storage: storage ?? temporaryStorage(), document: document, saveDelay: .zero)
    }

    // MARK: Items

    @Test func editsReachTheFile() throws {
        let storage = temporaryStorage()
        let first = DockItem.spacer()
        let second = DockItem.divider()
        let third = DockItem.app(at: safari)
        let store = store([first, second], in: storage)

        store.insert(third, at: 1)
        #expect(store.items.map(\.id) == [first.id, third.id, second.id])
        store.move(id: first.id, to: 2)
        #expect(store.items.map(\.id) == [third.id, second.id, first.id])
        store.move(id: first.id, before: third.id)
        #expect(store.items.map(\.id) == [first.id, third.id, second.id])
        store.remove(id: second.id)

        store.saveNow()
        #expect(try storage.load().activeProfile.pinnedItems.map(\.id) == [first.id, third.id])
    }

    @Test func updatingAnItemKeepsItsPlace() {
        let clock = DockItem.widget(BuiltInWidgetID.clock, settings: ["style": "analog"])
        let store = store([.spacer(), clock, .spacer()])
        var changed = clock
        changed.kind = DockItem.widget(BuiltInWidgetID.clock, settings: ["style": "digital"]).kind
        store.updateItem(changed)
        #expect(store.items.count == 3)
        #expect(store.items[1] == changed)
    }

    @Test func widgetSettingsAreEditedAsTheyAreNow() {
        let countdown = DockItem.widget(BuiltInWidgetID.countdown, settings: ["label": "Launch"])
        let store = store([countdown, .spacer()])
        store.updateWidgetSettings(id: countdown.id) { $0["date"] = "2026-12-29T09:00:00Z" }
        store.updateWidgetSettings(id: countdown.id) { $0["label"] = "Party" }
        #expect(store.items[0].widgetInstance?.settings == ["label": "Party", "date": "2026-12-29T09:00:00Z"])
        #expect(store.items.count == 2)
    }

    @Test func widgetSettingsOfOtherItemsAreLeftAlone() {
        let spacer = DockItem.spacer()
        let store = store([spacer])
        let before = store.document
        store.updateWidgetSettings(id: spacer.id) { $0["label"] = "x" }
        store.updateWidgetSettings(id: UUID()) { $0["label"] = "x" }
        #expect(store.document == before)
    }

    @Test func updatingAnItemThatIsGoneChangesNothing() {
        let store = store([.spacer()])
        let before = store.document
        store.updateItem(.divider())
        #expect(store.document == before)
    }

    @Test func pinsAnAppOrFolderOnlyOnce() {
        let store = store()
        #expect(store.addApp(at: safari))
        #expect(!store.addApp(at: safari))
        #expect(store.addFolder(at: downloads))
        #expect(!store.addFolder(at: downloads))
        #expect(store.items.count == 2)
    }

    @Test func replacingAppsLeavesOtherItems() {
        let spacer = DockItem.spacer()
        let store = store([spacer, .app(at: safari)])
        store.replaceApps(with: [mail])
        #expect(store.items.compactMap(\.appItem?.url.path) == [mail.path])
        #expect(store.items.first?.id == spacer.id)
    }

    @Test func settingsReachTheFile() throws {
        let storage = temporaryStorage()
        let store = store(in: storage)
        store.updateSettings { $0.iconSize = 72 }
        store.saveNow()
        #expect(store.settings.iconSize == 72)
        #expect(try storage.load().settings.iconSize == 72)
    }

    // MARK: Saving

    @Test func editsSaveThemselves() async throws {
        let storage = temporaryStorage()
        let store = store(in: storage)
        store.append(.spacer())
        for _ in 0 ..< 500 where !storage.exists {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(try storage.load().activeProfile.pinnedItems.count == 1)
    }

    @Test func aFailedSaveIsReportedAndClearedByTheNextOne() throws {
        let storage = temporaryStorage()
        let folder = storage.fileURL.deletingLastPathComponent()
        // A file where the folder should be, so the folder can't be created.
        try Data().write(to: folder)
        let store = store([.spacer()], in: storage)
        store.saveNow()
        #expect(store.lastError != nil)
        #expect(store.items.count == 1)

        try FileManager.default.removeItem(at: folder)
        store.saveNow()
        #expect(store.lastError == nil)
        #expect(try storage.load().activeProfile.pinnedItems.count == 1)
    }

    // MARK: Loading and importing

    @Test func aFileFromANewerVersionIsSetAsideUnchanged() throws {
        let storage = temporaryStorage()
        let folder = storage.fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var newer = DockDocument.firstRun()
        newer.version = DockDocument.currentVersion + 1
        let data = try DockStorage.encode(newer)
        try data.write(to: storage.fileURL)

        let store = DockStore.load(from: storage)
        #expect(!store.needsWelcome)
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        let backup = try #require(names.first { $0.contains("corrupt") })
        #expect(try Data(contentsOf: folder.appendingPathComponent(backup)) == data)
    }

    @Test func aFailedImportKeepsTheLayout() throws {
        let store = store([.spacer(), .divider()])
        let before = store.document
        #expect(throws: (any Error).self) { try store.importData(Data("not json".utf8)) }

        var newer = before
        newer.version = DockDocument.currentVersion + 1
        let error = #expect(throws: DockStorage.StorageError.self) {
            try store.importData(DockStorage.encode(newer))
        }
        #expect(error?.localizedDescription.contains("newer version of OpenDock") == true)
        #expect(store.document == before)
    }

    @Test func exportsWhatImportReads() throws {
        let original = store([.app(at: safari), .spacer(.small)])
        let copy = store()
        try copy.importData(original.exportData())
        #expect(copy.document.profiles == original.document.profiles)
        #expect(copy.settings == original.settings)
    }

    @Test func resettingKeepsThatTheWelcomeWindowWasSeen() {
        let store = store([.divider()])
        store.markWelcomeSeen()
        store.resetToFirstRun()
        #expect(!store.needsWelcome)
        #expect(store.profile.name == DockDocument.firstRun().activeProfile.name)
    }
}
