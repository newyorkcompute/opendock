import DockCore
import DockWidgetKit
import Foundation
import Testing

@testable import TimerWidgets

/// How the time widgets read their settings, and which alarms and countdowns the layout sets.
@MainActor
@Suite("Timer widget settings")
struct TimerSettingsTests {
    private func placement(
        _ typeID: String, _ settings: [String: String],
        onUpdate: @escaping @MainActor (WidgetInstance) -> Void = { _ in }
    ) -> WidgetPlacements.Placement {
        let id = UUID()
        return .init(
            id: id, instance: WidgetInstance(typeID: typeID, settings: settings),
            updater: WidgetSettingsUpdater(id: id, handler: onUpdate))
    }

    private func placements(_ active: [WidgetPlacements.Placement]) -> WidgetPlacements {
        WidgetPlacements(active: active, allIDs: Set(active.map(\.id)), mayRequestAccess: false)
    }

    private func alarmSettings(_ settings: [String: String]) -> AlarmSettings {
        AlarmSettings(instance: WidgetInstance(typeID: BuiltInWidgetID.alarm, settings: settings))
    }

    @Test func focusMinutesBecomeAPlanInSeconds() {
        let settings = FocusTimerSettings(
            instance: WidgetInstance(
                typeID: BuiltInWidgetID.focusTimer,
                settings: [
                    "focusMinutes": "50", "shortBreakMinutes": "10", "longBreakMinutes": "30",
                    "sessionsBeforeLongBreak": "3", "autoStart": "true", "notify": "false",
                ]))
        #expect(
            settings.plan
                == FocusTimer.Plan(focus: 3000, shortBreak: 600, longBreak: 1800, sessionsBeforeLongBreak: 3))
        #expect(settings.options == TimerSessions.FocusOptions(autoStart: true, notify: false))
    }

    @Test func unsetFocusSettingsAreTheClassicPomodoro() {
        let settings = FocusTimerSettings(instance: WidgetInstance(typeID: BuiltInWidgetID.focusTimer))
        #expect(settings.plan == FocusTimer.Plan())
        #expect(settings.options == TimerSessions.FocusOptions())
    }

    @Test(arguments: ["", "25:00", "7", "seven"])
    func anUnreadableAlarmTimeFallsBackToSeven(time: String) {
        #expect(alarmSettings(["time": time]).time == AlarmTime(hour: 7, minute: 0))
    }

    @Test func anUnknownRepeatIsAOneOff() {
        #expect(alarmSettings(["repeats": "fortnightly"]).repeats == .once)
        #expect(alarmSettings(["repeats": "daily"]).repeats == .daily)
    }

    @Test func labelsAreTrimmed() {
        #expect(alarmSettings(["label": "  Tea "]).label == "Tea")
    }

    @Test func onlyEnabledAlarmsAreSet() throws {
        let on = placement(BuiltInWidgetID.alarm, ["enabled": "true", "time": "06:30", "sound": "false"])
        let off = placement(BuiltInWidgetID.alarm, ["enabled": "false"])
        let unset = placement(BuiltInWidgetID.alarm, [:])
        let requests = AlarmWidget.requests(for: placements([on, off, unset]))
        #expect(requests.map(\.id) == [on.id])
        let request = try #require(requests.first)
        #expect(request.schedule.time == AlarmTime(hour: 6, minute: 30))
        #expect(!request.sound)
    }

    @Test func disablingAnAlarmChangesOnlyThatSetting() throws {
        var saved: WidgetInstance?
        let on = placement(BuiltInWidgetID.alarm, ["enabled": "true", "label": "Tea"]) { saved = $0 }
        let request = try #require(AlarmWidget.requests(for: placements([on])).first)
        request.disable()
        #expect(saved?.settings == ["enabled": "false", "label": "Tea"])
    }

    @Test func countdownsNeedADateAndNotifications() {
        let set = placement(BuiltInWidgetID.countdown, ["date": "2026-12-25T18:00:00Z", "label": " Dinner "])
        let quiet = placement(BuiltInWidgetID.countdown, ["date": "2026-12-25T18:00:00Z", "notify": "false"])
        let undated = placement(BuiltInWidgetID.countdown, [:])
        let garbled = placement(BuiltInWidgetID.countdown, ["date": "Christmas"])
        let requests = CountdownWidget.requests(for: placements([set, quiet, undated, garbled]))
        #expect(requests.map(\.id) == [set.id])
        #expect(requests.first?.label == "Dinner")
        #expect(requests.first?.target == Date(timeIntervalSince1970: 1_798_221_600))
    }
}
