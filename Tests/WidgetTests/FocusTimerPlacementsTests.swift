import DockCore
import DockWidgetKit
import Foundation
import Testing

@testable import TimerWidgets

@MainActor
@Suite("Focus timer placements")
struct FocusTimerPlacementsTests {
    @Test func aStartedTimerAdoptsChangedSettingsWithoutItsTile() {
        let id = UUID()
        // Without notifications, which need an app bundle to ask for permission.
        func place(focusMinutes: String) {
            let instance = WidgetInstance(
                typeID: BuiltInWidgetID.focusTimer, settings: ["focusMinutes": focusMinutes, "notify": "false"])
            let placement = WidgetPlacements.Placement(
                id: id, instance: instance, updater: WidgetSettingsUpdater(id: id) { _ in })
            FocusTimerWidget.placementsChanged(
                WidgetPlacements(active: [placement], allIDs: [id], mayRequestAccess: false))
        }
        defer { FocusTimerWidget.placementsChanged(WidgetPlacements(mayRequestAccess: false)) }

        place(focusMinutes: "25")
        TimerSessions.shared.toggleFocus(
            id, plan: FocusTimer.Plan(focus: 1500, shortBreak: 300, longBreak: 900, sessionsBeforeLongBreak: 4))
        #expect(TimerSessions.shared.focusTimers[id]?.plan.focus == 1500)

        place(focusMinutes: "50")
        #expect(TimerSessions.shared.focusTimers[id]?.plan.focus == 3000)
    }
}
