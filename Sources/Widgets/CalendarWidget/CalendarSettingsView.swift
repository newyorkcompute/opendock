import DockCore
import DockWidgetKit
import SwiftUI

/// Settings for one calendar tile.
struct CalendarSettingsView: View {
    @Environment(\.widgetUpdateSettings) private var updater
    private let instance: WidgetInstance

    init(instance: WidgetInstance) {
        self.instance = instance
    }

    var body: some View {
        Form {
            Toggle("Show next event", isOn: updater.boolBinding(CalendarSettings.showNextEvent, in: instance))
        }
    }
}
