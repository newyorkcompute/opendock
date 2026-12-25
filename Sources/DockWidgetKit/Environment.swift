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

/// Persists a widget instance's settings. Equatable by item ID so SwiftUI doesn't
/// invalidate every widget whenever the environment is rebuilt.
public struct WidgetSettingsUpdater: Equatable {
    public let id: UUID
    private let handler: @MainActor (WidgetInstance) -> Void

    public init(id: UUID, handler: @escaping @MainActor (WidgetInstance) -> Void) {
        self.id = id
        self.handler = handler
    }

    public static let noop = WidgetSettingsUpdater(id: UUID(uuid: UUID_NULL)) { _ in }

    public func callAsFunction(_ instance: WidgetInstance) {
        handler(instance)
    }

    /// Convenience: copy `instance`, set one key, persist.
    public func set(_ key: String, to value: String?, in instance: WidgetInstance) {
        var copy = instance
        copy.settings[key] = value
        handler(copy)
    }

    public static func == (lhs: WidgetSettingsUpdater, rhs: WidgetSettingsUpdater) -> Bool {
        lhs.id == rhs.id
    }
}

// Bindings for settings views, which keep their instance in `@State` and persist each
// change through the updater. Reads go through the key, so an invalid stored value shows
// as the default.
public extension WidgetSettingsUpdater {
    func stringBinding(_ key: WidgetSettingKey, in instance: Binding<WidgetInstance>) -> Binding<String> {
        Binding(
            get: { key.value(in: instance.wrappedValue.settings) },
            set: { newValue in
                instance.wrappedValue.settings[key.name] = newValue
                handler(instance.wrappedValue)
            }
        )
    }

    func boolBinding(_ key: WidgetSettingKey, in instance: Binding<WidgetInstance>) -> Binding<Bool> {
        Binding(
            get: { key.boolValue(in: instance.wrappedValue.settings) },
            set: { newValue in
                instance.wrappedValue.settings[key.name] = newValue ? "true" : "false"
                handler(instance.wrappedValue)
            }
        )
    }

    /// For an `.integer` key, in a `Stepper`.
    func intBinding(_ key: WidgetSettingKey, in instance: Binding<WidgetInstance>) -> Binding<Int> {
        Binding(
            get: { key.intValue(in: instance.wrappedValue.settings) },
            set: { newValue in
                instance.wrappedValue.settings[key.name] = String(newValue)
                handler(instance.wrappedValue)
            }
        )
    }

    /// For a `.choice` key whose allowed values are `Choice`'s raw values, in a `Picker`
    /// whose tags are `Choice` cases. A stored value that isn't one of them (including an
    /// empty "not set" default) reads as `fallback`.
    func choiceBinding<Choice: RawRepresentable>(
        _ key: WidgetSettingKey, in instance: Binding<WidgetInstance>, default fallback: Choice
    ) -> Binding<Choice> where Choice.RawValue == String {
        Binding(
            get: { Choice(rawValue: key.value(in: instance.wrappedValue.settings)) ?? fallback },
            set: { newValue in
                instance.wrappedValue.settings[key.name] = newValue.rawValue
                handler(instance.wrappedValue)
            }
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
