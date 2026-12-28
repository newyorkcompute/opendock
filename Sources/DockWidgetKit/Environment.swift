import DockCore
import SwiftUI

// Environment values the shell injects so widgets can adapt without knowing about it.

public extension EnvironmentValues {
    /// Height, in points, that dock items (and therefore widget tiles) should be. Inside a
    /// widget it includes the widget's magnification, so a tile sized from it is laid out
    /// again, with sharp text, at each magnified size.
    @Entry var dockIconSize: Double = 48

    /// How far the dock has magnified this widget, 1 at rest. Already part of
    /// `dockIconSize`; multiply sizes in fixed points by it.
    @Entry var dockWidgetScale: Double = 1

    /// The screen edge the dock is on. On a side edge the dock is a column an icon wide,
    /// and tiles stack their content rather than lining it up (see `WidgetTile`).
    @Entry var dockEdge: DockSettings.Edge = .bottom

    /// True when the dock behind the tiles is clear glass, which shows the wallpaper almost
    /// unchanged. Tiles then need a surface that keeps their text readable (see `WidgetTile`).
    @Entry var dockIsClearGlass: Bool = false

    /// False while nobody can see the dock: it's hidden off-screen, a full-screen app covers
    /// it, or the displays are asleep. Widgets should pause expensive polling and animations
    /// when this is false.
    @Entry var dockIsVisible: Bool = true

    /// False while the welcome window is up on a fresh install. Widgets shouldn't ask for a
    /// permission on their own until it's true, so the system prompt doesn't compete with
    /// the welcome window. Asking because the user clicked something is still fine.
    @Entry var widgetsMayRequestAccess: Bool = true

    /// Call to persist changed settings for the current widget instance.
    @Entry var widgetUpdateSettings = WidgetSettingsUpdater.noop
}

/// Persists changes to a widget instance's settings. Each change is applied to the settings
/// as they are stored at that moment, so a view that was drawn a while ago can't undo what
/// was changed somewhere else. Equatable by item ID so SwiftUI doesn't invalidate every
/// widget whenever the environment is rebuilt.
public struct WidgetSettingsUpdater: Equatable {
    /// Changes the stored settings in place.
    public typealias Edit = (inout [String: String]) -> Void

    public let id: UUID
    private let handler: @MainActor (Edit) -> Void

    public init(id: UUID, handler: @escaping @MainActor (Edit) -> Void) {
        self.id = id
        self.handler = handler
    }

    /// Saves to the widget with item ID `id` in the store's active profile.
    public init(id: UUID, store: DockStore) {
        self.init(id: id) { [store] edit in store.updateWidgetSettings(id: id, edit) }
    }

    public static let noop = WidgetSettingsUpdater(id: UUID(uuid: UUID_NULL)) { _ in }

    /// Changes several keys at once. Touch only the keys that should change.
    public func callAsFunction(_ edit: Edit) {
        handler(edit)
    }

    /// Changes one key, or removes it when `value` is nil.
    public func set(_ key: String, to value: String?) {
        handler { $0[key] = value }
    }

    public static func == (lhs: WidgetSettingsUpdater, rhs: WidgetSettingsUpdater) -> Bool {
        lhs.id == rhs.id
    }
}

// Bindings for settings views, which are drawn again with the new instance after each
// change. Reads go through the key, so an invalid stored value shows as the default.
public extension WidgetSettingsUpdater {
    func stringBinding(_ key: WidgetSettingKey, in instance: WidgetInstance) -> Binding<String> {
        Binding(
            get: { key.value(in: instance.settings) },
            set: { set(key.name, to: $0) }
        )
    }

    func boolBinding(_ key: WidgetSettingKey, in instance: WidgetInstance) -> Binding<Bool> {
        Binding(
            get: { key.boolValue(in: instance.settings) },
            set: { set(key.name, to: $0 ? "true" : "false") }
        )
    }

    /// For an `.integer` key, in a `Stepper`.
    func intBinding(_ key: WidgetSettingKey, in instance: WidgetInstance) -> Binding<Int> {
        Binding(
            get: { key.intValue(in: instance.settings) },
            set: { set(key.name, to: String($0)) }
        )
    }

    /// For a `.choice` key whose allowed values are `Choice`'s raw values, in a `Picker`
    /// whose tags are `Choice` cases. A stored value that isn't one of them (including an
    /// empty "not set" default) reads as `fallback`.
    func choiceBinding<Choice: RawRepresentable>(
        _ key: WidgetSettingKey, in instance: WidgetInstance, default fallback: Choice
    ) -> Binding<Choice> where Choice.RawValue == String {
        Binding(
            get: { Choice(rawValue: key.value(in: instance.settings)) ?? fallback },
            set: { set(key.name, to: $0.rawValue) }
        )
    }
}

/// Standard sizing helpers so all widgets agree on proportions.
public enum WidgetMetrics {
    /// Corner radius for a tile at the given icon size.
    public static func cornerRadius(for iconSize: Double) -> Double {
        max(10, iconSize * 0.26)
    }

    /// Horizontal padding inside a tile.
    public static func horizontalPadding(for iconSize: Double) -> Double {
        max(8, iconSize * 0.22)
    }

    /// Horizontal padding inside a tile that is only an icon wide (on a side edge).
    public static func compactHorizontalPadding(for iconSize: Double) -> Double {
        max(3, iconSize * 0.08)
    }

    /// Vertical padding inside a tile whose height follows its content (on a side edge).
    public static func verticalPadding(for iconSize: Double) -> Double {
        max(5, iconSize * 0.12)
    }

    /// Smallest text drawn in a tile, in points. Below this, captions at the small end of
    /// the icon-size slider are hard to read.
    public static let minimumTextSize = 11.0

    /// Primary text size for a tile at the given icon size.
    public static func primaryFontSize(for iconSize: Double) -> Double {
        max(12, iconSize * 0.34)
    }

    /// Secondary/caption text size. Never under `minimumTextSize`.
    public static func secondaryFontSize(for iconSize: Double) -> Double {
        max(minimumTextSize, iconSize * 0.2)
    }

    /// How far `fontSize` may shrink and still stay at `minimumTextSize`. A size already
    /// at the floor does not shrink (`1`).
    public static func minimumReadableScale(for fontSize: Double) -> Double {
        guard fontSize > minimumTextSize else { return 1 }
        return minimumTextSize / fontSize
    }
}
