import AppKit
import DockCore
import DockWidgetKit
import SwiftUI
import Testing

@MainActor
@Suite("Widget registry")
struct WidgetRegistryTests {
    private let drop = WidgetDrop(texts: ["hello"])

    @Test func registersEachTypeOnceInOrder() {
        let registry = WidgetRegistry()
        registry.register([NoteWidget.self, PlainWidget.self, NoteWidget.self])
        #expect(registry.descriptors.map(\.typeID) == [NoteWidget.typeID, PlainWidget.typeID])
        #expect(registry.descriptors.first?.displayName == "Note")
        #expect(registry.settingsSchemas.keys.sorted() == [NoteWidget.typeID, PlainWidget.typeID].sorted())
    }

    @Test func aNewInstanceStartsWithTheSchemasDefaults() {
        #expect(NoteWidget.makeInstance().settings == ["text": "hi"])
        #expect(PlainWidget.makeInstance().settings.isEmpty)
    }

    @Test func aWidgetFromANewerBuildIsAnUnknownWidget() {
        let registry = WidgetRegistry()
        registry.register(NoteWidget.self)
        let unknown = WidgetInstance(typeID: "com.example.future")
        #expect(registry.widget(for: unknown) == nil)
        #expect(registry.displayName(for: unknown) == "Unknown widget")
        #expect(registry.popout(for: unknown) == nil)
        #expect(!registry.acceptsDrop(drop, on: unknown))
        #expect(!registry.performDrop(drop, on: unknown))
        #expect(registry.displayName(for: NoteWidget.makeInstance()) == "Note")
    }

    @Test func dropsGoToWidgetsThatTakeThem() {
        let registry = WidgetRegistry()
        registry.register([NoteWidget.self, PlainWidget.self])
        #expect(registry.acceptsDrop(drop, on: NoteWidget.makeInstance()))
        #expect(registry.performDrop(drop, on: NoteWidget.makeInstance()))
        #expect(!registry.acceptsDrop(WidgetDrop(), on: NoteWidget.makeInstance()))
        #expect(!registry.acceptsDrop(drop, on: PlainWidget.makeInstance()))
        #expect(!registry.performDrop(drop, on: PlainWidget.makeInstance()))
    }

    @Test func aDropReadsFilesAndLinksFromThePasteboard() throws {
        let pasteboard = NSPasteboard(name: .init("opendock-tests-\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        let file = URL(fileURLWithPath: "/tmp/a.txt")
        let link = try #require(URL(string: "https://example.com/page"))
        pasteboard.clearContents()
        #expect(WidgetDrop(pasteboard: pasteboard).isEmpty)
        pasteboard.writeObjects([file as NSURL, link as NSURL])
        let drop = WidgetDrop(pasteboard: pasteboard)
        #expect(drop.urls == [file, link])
        #expect(drop.fileURLs == [file])
        #expect(!drop.isEmpty)
    }

    @Test func settingOneKeyKeepsTheOthers() {
        var settings = ["text": "a", "color": "red"]
        let updater = WidgetSettingsUpdater(id: UUID()) { $0(&settings) }
        updater.set("text", to: "b")
        #expect(settings == ["text": "b", "color": "red"])
        updater.set("color", to: nil)
        #expect(settings == ["text": "b"])
    }

    /// Settings can stay open on a widget while its popover changes it in the dock.
    @Test func aSettingsViewDrawnEarlierDoesNotUndoLaterChanges() {
        let item = DockItem.widget(NoteWidget.typeID, settings: ["text": "a", "color": "red"])
        let profile = DockProfile(name: "Test", items: [item])
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("opendock-tests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("dock.json")
        let store = DockStore(
            storage: DockStorage(fileURL: file),
            document: DockDocument(profiles: [profile], activeProfileID: profile.id))
        let text = WidgetSettingKey("text", type: .text, default: "", summary: "The text.")
        let drawnEarlier = WidgetSettingsUpdater(id: item.id, store: store)
            .stringBinding(
                text, in: WidgetInstance(typeID: NoteWidget.typeID, settings: ["text": "a", "color": "red"]))

        WidgetSettingsUpdater(id: item.id, store: store).set("color", to: "blue")
        drawnEarlier.wrappedValue = "b"
        #expect(store.items.first?.widgetInstance?.settings == ["text": "b", "color": "blue"])
    }
}

/// The observer tells widgets about the layout through static methods, so these tests share
/// one record and take turns.
@MainActor
@Suite("Widget placement observer", .serialized)
struct WidgetPlacementObserverTests {
    private func makeStore(_ items: [DockItem], hasSeenWelcome: Bool = true) -> DockStore {
        let profile = DockProfile(name: "Test", items: items)
        var document = DockDocument(profiles: [profile], activeProfileID: profile.id)
        document.hasSeenWelcome = hasSeenWelcome
        let file = FileManager.default.temporaryDirectory
            .appendingPathComponent("opendock-tests-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("dock.json")
        return DockStore(storage: DockStorage(fileURL: file), document: document)
    }

    private func observe(_ store: DockStore) -> WidgetPlacementObserver {
        NoteWidget.placements = []
        PlacedWidget.placements = []
        let registry = WidgetRegistry()
        registry.register([NoteWidget.self, PlacedWidget.self])
        let observer = WidgetPlacementObserver(store: store, registry: registry)
        observer.start()
        return observer
    }

    /// Lets the observer's queued look at the layout run.
    private func settle() async {
        for _ in 0 ..< 20 { await Task.yield() }
    }

    @Test func everyWidgetHearsWhereItIsAtTheStart() async {
        let note = DockItem.widget(NoteWidget.typeID)
        let observer = observe(makeStore([note]))
        #expect(NoteWidget.placements.map { $0.active.map(\.id) } == [[note.id]])
        #expect(PlacedWidget.placements.map(\.allIDs) == [[]], "one with no instances hears that")
        withExtendedLifetime(observer) {}
    }

    @Test func onlyTheWidgetThatChangedIsCalled() async {
        let store = makeStore([DockItem.widget(NoteWidget.typeID)])
        let observer = observe(store)
        let placed = DockItem.widget(PlacedWidget.typeID)
        store.append(placed)
        await settle()
        #expect(PlacedWidget.placements.last?.active.map(\.id) == [placed.id])
        #expect(NoteWidget.placements.count == 1)

        store.remove(id: placed.id)
        await settle()
        #expect(PlacedWidget.placements.last?.allIDs.isEmpty == true, "it keeps watching after the first change")
        #expect(PlacedWidget.placements.count == 3)
        #expect(NoteWidget.placements.count == 1)
        withExtendedLifetime(observer) {}
    }

    @Test func closingTheWelcomeWindowAllowsAskingForAccess() async {
        let store = makeStore([DockItem.widget(NoteWidget.typeID)], hasSeenWelcome: false)
        let observer = observe(store)
        #expect(NoteWidget.placements.last?.mayRequestAccess == false)
        store.markWelcomeSeen()
        await settle()
        #expect(NoteWidget.placements.last?.mayRequestAccess == true)
        withExtendedLifetime(observer) {}
    }

    @Test func aPlacementsUpdaterSavesToItsOwnItem() async throws {
        let first = DockItem.widget(NoteWidget.typeID, settings: ["text": "a"])
        let second = DockItem.widget(NoteWidget.typeID, settings: ["text": "b"])
        let store = makeStore([first, second])
        let observer = observe(store)
        let placement = try #require(NoteWidget.placements.last?.active.last)
        placement.updater.set("text", to: "c")
        await settle()
        #expect(NoteWidget.placements.last?.active.map { $0.instance.settings["text"] } == ["a", "c"])
        #expect(store.items.map(\.id) == [first.id, second.id])
        withExtendedLifetime(observer) {}
    }
}

/// Takes text drops and has a setting.
@MainActor
private enum NoteWidget: DockWidget {
    static let typeID = "com.example.widget.note"
    static let displayName = "Note"
    static let systemImage = "note"
    static let summary = "A note."
    static let settingsSchema = WidgetSettingsSchema([
        WidgetSettingKey("text", type: .text, default: "hi", summary: "The text.")
    ])
    static var placements: [WidgetPlacements] = []

    static func makeView(instance: WidgetInstance) -> AnyView { AnyView(EmptyView()) }
    static func acceptsDrop(_ drop: WidgetDrop, instance: WidgetInstance) -> Bool { !drop.texts.isEmpty }
    static func performDrop(_ drop: WidgetDrop, instance: WidgetInstance) -> Bool { !drop.texts.isEmpty }
    static func placementsChanged(_ placements: WidgetPlacements) { self.placements.append(placements) }
}

/// Implements only what a widget has to.
@MainActor
private enum PlainWidget: DockWidget {
    static let typeID = "com.example.widget.plain"
    static let displayName = "Plain"
    static let systemImage = "square"
    static let summary = "Nothing much."

    static func makeView(instance: WidgetInstance) -> AnyView { AnyView(EmptyView()) }
}

/// Records its placements.
@MainActor
private enum PlacedWidget: DockWidget {
    static let typeID = "com.example.widget.placed"
    static let displayName = "Placed"
    static let systemImage = "square"
    static let summary = "Knows where it is."
    static var placements: [WidgetPlacements] = []

    static func makeView(instance: WidgetInstance) -> AnyView { AnyView(EmptyView()) }
    static func placementsChanged(_ placements: WidgetPlacements) { self.placements.append(placements) }
}
