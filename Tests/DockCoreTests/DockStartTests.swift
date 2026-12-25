import Foundation
import Testing

@testable import DockCore

@Suite("Starting from Apple's Dock")
@MainActor
struct DockStartTests {
    private let slack = URL(fileURLWithPath: "/Applications/Slack.app")
    private let xcode = URL(fileURLWithPath: "/Applications/Xcode.app")
    private let projects = URL(fileURLWithPath: "/Users/me/Projects")

    private var appleDock: DockStart {
        DockStart(apps: [.app(at: slack), .spacer(), .app(at: xcode)], folders: [.folder(at: projects)])
    }

    private func temporaryStorage() -> DockStorage {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("opendock-tests-\(UUID().uuidString)", isDirectory: true)
        return DockStorage(fileURL: dir.appendingPathComponent("dock.json"))
    }

    private func appPaths(_ store: DockStore) -> [String] {
        store.items.compactMap(\.appItem?.url.normalizedPath)
    }

    private func folderPaths(_ store: DockStore) -> [String] {
        store.items.compactMap(\.folderItem?.url.normalizedPath)
    }

    @Test func freshInstallCopiesAppleDock() throws {
        let storage = temporaryStorage()
        let store = DockStore.load(from: storage, appleDock: appleDock)
        #expect(appPaths(store) == [slack.path, xcode.path])
        #expect(folderPaths(store) == [projects.path])
        #expect(store.items.contains { $0.isSpacer })
        #expect(store.items.contains { $0.isWidget })
        #expect(store.showsTrash)
        #expect(store.startChoice?.usesAppleDock == true)
        #expect(try storage.load() == store.document)
    }

    @Test func freshInstallWithoutAppleDockGetsTheStarterApps() {
        let store = DockStore.load(from: temporaryStorage(), appleDock: nil)
        #expect(store.startChoice == nil)
        #expect(folderPaths(store).count == DockStart.starter().folderCount)
        #expect(appPaths(store).count == DockStart.starter().appCount)
    }

    /// Apple's Dock isn't even read when there's already a file.
    @Test func existingLayoutIsNeverReplaced() throws {
        let storage = temporaryStorage()
        let saved = DockStore(storage: storage, document: .firstRun(), saveDelay: .zero)
        saved.append(.app(at: xcode))
        saved.saveNow()

        func unexpectedRead() -> DockStart? {
            Issue.record("Read Apple's Dock for an existing layout")
            return appleDock
        }
        let store = DockStore.load(from: storage, appleDock: unexpectedRead())
        #expect(store.document == saved.document)
        #expect(store.startChoice == nil)
    }

    @Test func unreadableLayoutDoesNotCopyAppleDock() throws {
        let storage = temporaryStorage()
        try FileManager.default.createDirectory(
            at: storage.fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: storage.fileURL)
        let store = DockStore.load(from: storage, appleDock: appleDock)
        #expect(store.startChoice == nil)
        #expect(!appPaths(store).contains(slack.path))
    }

    @Test func switchingToTheStarterAppsAndBackKeepsWhatWasAdded() {
        let store = DockStore.load(from: temporaryStorage(), appleDock: appleDock)
        let original = store.items
        let added = DockItem.widget(BuiltInWidgetID.weather)
        store.append(added)

        store.setStartsFromAppleDock(false)
        #expect(store.startChoice?.usesAppleDock == false)
        #expect(!appPaths(store).contains(slack.path))
        #expect(!folderPaths(store).contains(projects.path))
        #expect(!store.items.contains { $0.isSpacer })
        #expect(store.items.last?.id == added.id)

        store.setStartsFromAppleDock(true)
        #expect(store.items == original + [added])
        #expect(store.showsTrash)
    }

    @Test func switchingDoesNotDuplicateAnAppTheUserAdded() {
        let store = DockStore.load(from: temporaryStorage(), appleDock: appleDock)
        store.setStartsFromAppleDock(false)
        store.append(.app(at: slack))
        store.setStartsFromAppleDock(true)
        #expect(appPaths(store).count { $0 == slack.path } == 1)
    }

    @Test func switchingAfterRemovingEverythingStillWorks() {
        let store = DockStore.load(from: temporaryStorage(), appleDock: appleDock)
        for item in store.items { store.remove(id: item.id) }
        store.setStartsFromAppleDock(false)
        store.setStartsFromAppleDock(true)
        #expect(appPaths(store) == [slack.path, xcode.path])
        #expect(folderPaths(store) == [projects.path])
        #expect(store.showsTrash)
    }

    @Test func choiceEndsWithTheWelcomeResetAndImport() throws {
        let seen = DockStore.load(from: temporaryStorage(), appleDock: appleDock)
        seen.markWelcomeSeen()
        #expect(seen.startChoice == nil)
        let items = seen.items
        seen.setStartsFromAppleDock(false)
        #expect(seen.items == items)

        let reset = DockStore.load(from: temporaryStorage(), appleDock: appleDock)
        reset.resetToFirstRun()
        #expect(reset.startChoice == nil)

        let imported = DockStore.load(from: temporaryStorage(), appleDock: appleDock)
        try imported.importData(DockStorage.encode(.firstRun()))
        #expect(imported.startChoice == nil)
    }
}
