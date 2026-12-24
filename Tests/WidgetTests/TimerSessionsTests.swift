import DockCore
import Foundation
import Testing

@testable import TimerWidgets

/// The live timers behind the four time widgets: what rings, when, and what stops it. Time
/// is set by hand and `fireDue()` called directly, so nothing sleeps or makes a sound.
@MainActor
@Suite("Timer sessions")
struct TimerSessionsTests {
    private let id = UUID()
    private let plan = FocusTimer.Plan(focus: 600, shortBreak: 120, longBreak: 300, sessionsBeforeLongBreak: 2)

    /// Sessions on a clock that starts at noon, and what they asked to be shown or played.
    private func makeSessions() throws -> (sessions: TimerSessions, clock: Clock, alerts: RecordedAlerts) {
        let noon = try #require(
            Calendar.current.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 12)))
        let clock = Clock(now: noon)
        let alerts = RecordedAlerts()
        let sessions = TimerSessions(alerts: alerts)
        sessions.now = { clock.now }
        return (sessions, clock, alerts)
    }

    private func alarm(
        _ id: UUID, at date: Date, repeats: AlarmRepeat = .once, label: String = "", sound: Bool = true,
        disable: @escaping () -> Void = {}
    ) -> TimerSessions.AlarmRequest {
        TimerSessions.AlarmRequest(
            id: id, schedule: AlarmSchedule(time: AlarmTime(of: date, calendar: .current), repeats: repeats),
            label: label, sound: sound, disable: disable)
    }

    // MARK: Focus timer

    @Test func aFinishedFocusSessionMovesToTheBreakAndNotifies() throws {
        let (sessions, clock, alerts) = try makeSessions()
        sessions.toggleFocus(id, plan: plan)
        #expect(alerts.authorizationRequests == 1)

        clock.now += 599
        sessions.fireDue()
        #expect(alerts.posts.isEmpty, "a second to go")

        clock.now += 1
        sessions.fireDue()
        let timer = try #require(sessions.focusTimers[id])
        #expect(timer.phase == .shortBreak)
        #expect(!timer.isRunning, "breaks wait for a click unless auto-start is on")
        #expect(alerts.posts.map(\.title) == ["Focus session over"])
        #expect(alerts.posts.first?.body == "Time for a 2 min break.")
        #expect(alerts.chimes == 1)
    }

    @Test func autoStartRunsThroughTheWholeCycle() throws {
        let (sessions, clock, alerts) = try makeSessions()
        sessions.updateFocus(id, plan: plan, options: .init(autoStart: true, notify: true))
        sessions.toggleFocus(id, plan: plan)
        for length in [600.0, 120, 600, 300] {
            clock.now += length
            sessions.fireDue()
        }
        #expect(
            alerts.posts.map(\.body) == [
                "Time for a 2 min break.",
                "Back to focus: session 2 of 2, 10 min.",
                "Cycle complete. Take a 5 min break.",
                "Back to focus: session 1 of 2, 10 min.",
            ])
        #expect(sessions.focusTimers[id]?.isRunning == true)
    }

    @Test func aTimerWithNotificationsOffIsSilent() throws {
        let (sessions, clock, alerts) = try makeSessions()
        sessions.updateFocus(id, plan: plan, options: .init(autoStart: false, notify: false))
        sessions.toggleFocus(id, plan: plan)
        clock.now += 600
        sessions.fireDue()
        #expect(sessions.focusTimers[id]?.phase == .shortBreak)
        #expect(alerts.authorizationRequests == 0)
        #expect(alerts.posts.isEmpty)
        #expect(alerts.chimes == 0)
    }

    @Test func aPausedTimerNeverRunsOut() throws {
        let (sessions, clock, alerts) = try makeSessions()
        sessions.toggleFocus(id, plan: plan)
        clock.now += 60
        sessions.toggleFocus(id, plan: plan)
        clock.now += 10_000
        sessions.fireDue()
        #expect(sessions.focusTimers[id]?.phase == .focus)
        #expect(sessions.focusTimers[id]?.remaining(at: clock.now) == 540)
        #expect(alerts.posts.isEmpty)
    }

    @Test func resettingTwiceGoesBackToTheFirstSession() throws {
        let (sessions, _, _) = try makeSessions()
        sessions.skipFocus(id, plan: plan)
        sessions.skipFocus(id, plan: plan)
        sessions.toggleFocus(id, plan: plan)
        sessions.resetFocus(id, plan: plan)
        #expect(sessions.focusTimers[id]?.isIdle == true)
        #expect(sessions.focusTimers[id]?.completedSessions == 1, "the first reset only restarts the phase")
        sessions.resetFocus(id, plan: plan)
        #expect(sessions.focusTimers[id]?.completedSessions == 0)
    }

    @Test func newDurationsReachATimerThatHasNotStarted() throws {
        let (sessions, _, _) = try makeSessions()
        #expect(sessions.focusTimer(for: id, plan: plan).duration == 600)
        sessions.skipFocus(id, plan: plan)
        sessions.updateFocus(id, plan: .init(focus: 600, shortBreak: 60), options: .init())
        #expect(sessions.focusTimers[id]?.duration == 60)
    }

    @Test func pruningForgetsOnlyRemovedTimers() throws {
        let (sessions, clock, alerts) = try makeSessions()
        let removed = UUID()
        sessions.toggleFocus(id, plan: plan)
        sessions.toggleFocus(removed, plan: plan)
        sessions.pruneFocusTimers(keeping: [id])
        #expect(Set(sessions.focusTimers.keys) == [id])
        clock.now += 600
        sessions.fireDue()
        #expect(alerts.posts.map(\.identifier) == ["focus-\(id.uuidString)"])
    }

    // MARK: Stopwatch

    @Test func stopwatchesAreKeptByItem() throws {
        let (sessions, clock, _) = try makeSessions()
        let other = UUID()
        sessions.toggleStopwatch(id)
        clock.now += 10
        sessions.lapStopwatch(id)
        sessions.toggleStopwatch(other)
        clock.now += 5
        #expect(sessions.stopwatch(for: id).elapsed(at: clock.now) == 15)
        #expect(sessions.stopwatch(for: id).laps.map(\.duration) == [10])
        #expect(sessions.stopwatch(for: other).elapsed(at: clock.now) == 5)

        sessions.pruneStopwatches(keeping: [other])
        #expect(!sessions.stopwatch(for: id).hasStarted)
        sessions.resetStopwatch(other)
        #expect(sessions.stopwatches.isEmpty)
    }

    // MARK: Alarm

    @Test func aOneOffAlarmRingsOnceAndTurnsItselfOff() throws {
        let (sessions, clock, alerts) = try makeSessions()
        var disabled = 0
        let time = clock.now + 300
        sessions.syncAlarms([alarm(id, at: time, label: "Tea") { disabled += 1 }], mayPrompt: true)
        #expect(sessions.armedAlarms[id] == time)
        #expect(alerts.authorizationRequests == 1)

        clock.now = time
        sessions.fireDue()
        #expect(sessions.isRinging(id))
        #expect(alerts.posts.map(\.title) == ["Tea"])
        #expect(alerts.isRinging)
        #expect(disabled == 0, "still ringing")

        sessions.stopAlarm(id)
        #expect(!sessions.isRinging(id))
        #expect(!alerts.isRinging)
        #expect(alerts.withdrawn == ["alarm-\(id.uuidString)"])
        #expect(disabled == 1)
        #expect(sessions.armedAlarms.isEmpty)
    }

    @Test func aRepeatingAlarmIsSetForTheNextDay() throws {
        let (sessions, clock, _) = try makeSessions()
        var disabled = false
        let time = clock.now + 300
        sessions.syncAlarms([alarm(id, at: time, repeats: .daily) { disabled = true }], mayPrompt: false)
        clock.now = time
        sessions.fireDue()
        sessions.stopAlarm(id)
        #expect(!disabled)
        #expect(sessions.armedAlarms[id] == Calendar.current.date(byAdding: .day, value: 1, to: time))
    }

    @Test func anIgnoredAlarmGivesUp() throws {
        let (sessions, clock, alerts) = try makeSessions()
        var disabled = false
        sessions.syncAlarms([alarm(id, at: clock.now + 60) { disabled = true }], mayPrompt: false)
        clock.now += 60
        sessions.fireDue()
        clock.now += TimerSessions.ringDuration - 1
        sessions.fireDue()
        #expect(alerts.isRinging)
        clock.now += 1
        sessions.fireDue()
        #expect(!sessions.isRinging(id))
        #expect(!alerts.isRinging)
        #expect(disabled)
    }

    @Test func snoozingRingsAgainLater() throws {
        let (sessions, clock, alerts) = try makeSessions()
        var disabled = false
        sessions.syncAlarms([alarm(id, at: clock.now + 60) { disabled = true }], mayPrompt: false)
        clock.now += 60
        sessions.fireDue()
        sessions.snoozeAlarm(id, minutes: 9)
        #expect(!alerts.isRinging)
        #expect(!disabled, "a snoozed alarm isn't finished")
        clock.now += 9 * 60
        sessions.fireDue()
        #expect(sessions.isRinging(id))
        #expect(alerts.isRinging)
        #expect(alerts.posts.count == 2)
    }

    @Test func aSilentAlarmNotifiesWithoutTheRingingSound() throws {
        let (sessions, clock, alerts) = try makeSessions()
        sessions.syncAlarms([alarm(id, at: clock.now + 60, sound: false)], mayPrompt: false)
        clock.now += 60
        sessions.fireDue()
        #expect(alerts.posts.map(\.title) == ["Alarm"], "an alarm without a label still says what it is")
        #expect(alerts.posts.first?.sound == false)
        #expect(!alerts.isRinging)
    }

    @Test func theSoundLastsUntilEveryAudibleAlarmIsStopped() throws {
        let (sessions, clock, alerts) = try makeSessions()
        let second = UUID()
        let time = clock.now + 60
        sessions.syncAlarms([alarm(id, at: time), alarm(second, at: time)], mayPrompt: false)
        clock.now = time
        sessions.fireDue()
        sessions.stopAlarm(id)
        #expect(alerts.isRinging)
        sessions.stopAlarm(second)
        #expect(!alerts.isRinging)
    }

    @Test func stoppingTheOnlyAudibleAlarmStopsTheSoundWhileASilentOneRings() throws {
        let (sessions, clock, alerts) = try makeSessions()
        let silent = UUID()
        let time = clock.now + 60
        sessions.syncAlarms([alarm(id, at: time), alarm(silent, at: time, sound: false)], mayPrompt: false)
        clock.now = time
        sessions.fireDue()
        #expect(alerts.isRinging)
        sessions.stopAlarm(id)
        #expect(sessions.isRinging(silent))
        #expect(!alerts.isRinging)
    }

    @Test func removingARingingAlarmSilencesIt() throws {
        let (sessions, clock, alerts) = try makeSessions()
        sessions.syncAlarms([alarm(id, at: clock.now + 60)], mayPrompt: false)
        clock.now += 60
        sessions.fireDue()
        sessions.syncAlarms([], mayPrompt: true)
        #expect(!sessions.isRinging(id))
        #expect(!alerts.isRinging)
        #expect(alerts.authorizationRequests == 0, "nothing is set, so there's nothing to ask for")
    }

    @Test func stoppingOrSnoozingAnAlarmThatIsNotRingingDoesNothing() throws {
        let (sessions, clock, alerts) = try makeSessions()
        let time = clock.now + 60
        sessions.syncAlarms([alarm(id, at: time)], mayPrompt: false)
        sessions.stopAlarm(id)
        sessions.snoozeAlarm(id, minutes: 5)
        #expect(sessions.armedAlarms[id] == time)
        #expect(alerts.withdrawn.isEmpty)
    }

    // MARK: Countdown

    @Test func aCountdownNotifiesOnceWhenItArrives() throws {
        let (sessions, clock, alerts) = try makeSessions()
        let unnamed = UUID()
        sessions.syncCountdowns([
            .init(id: id, target: clock.now + 60, label: "Launch"),
            .init(id: unnamed, target: clock.now + 120, label: ""),
        ])
        clock.now += 60
        sessions.fireDue()
        sessions.fireDue()
        #expect(alerts.posts.map(\.title) == ["Launch"])
        clock.now += 60
        sessions.fireDue()
        #expect(alerts.posts.map(\.title) == ["Launch", "Countdown"])
        #expect(alerts.chimes == 2)
    }

    @Test func aCountdownAlreadyPastOrRemovedStaysQuiet() throws {
        let (sessions, clock, alerts) = try makeSessions()
        sessions.syncCountdowns([.init(id: id, target: clock.now - 1, label: "Past")])
        sessions.fireDue()
        sessions.syncCountdowns([.init(id: id, target: clock.now + 60, label: "Removed")])
        sessions.syncCountdowns([])
        clock.now += 60
        sessions.fireDue()
        #expect(alerts.posts.isEmpty)
    }
}

@MainActor
private final class Clock {
    var now: Date
    init(now: Date) { self.now = now }
}

@MainActor
private final class RecordedAlerts: TimerAlerts {
    struct Post {
        var title: String
        var body: String
        var identifier: String
        var sound: Bool
    }

    var authorizationRequests = 0
    var posts: [Post] = []
    var withdrawn: [String] = []
    var chimes = 0
    var isRinging = false

    func requestAuthorizationIfNeeded() { authorizationRequests += 1 }
    func post(title: String, body: String, identifier: String, sound: Bool) {
        posts.append(Post(title: title, body: body, identifier: identifier, sound: sound))
    }
    func withdraw(identifier: String) { withdrawn.append(identifier) }
    func chime() { chimes += 1 }
    func startRinging() { isRinging = true }
    func stopRinging() { isRinging = false }
}
