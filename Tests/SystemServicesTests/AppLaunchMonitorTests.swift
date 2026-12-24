import DockCore
import Foundation
import Testing

@testable import SystemServices

/// When a launching app's icon stops bouncing. `AppLaunchTrackerTests` covers the matching.
@MainActor
@Suite("App launch monitor")
struct AppLaunchMonitorTests {
    private let app = AppItem(
        url: URL(fileURLWithPath: "/Applications/OpenDockTestApp.app"), bundleIdentifier: "com.example.opendock-test")

    @Test func aFailedLaunchEndsOnce() {
        let monitor = AppLaunchMonitor()
        var ended: [AppItem] = []
        monitor.onLaunchEnded = { ended.append($0) }
        monitor.launchRequested(app)
        #expect(ended.isEmpty)
        monitor.launchCompleted(app, result: .failed)
        monitor.launchCompleted(app, result: .failed)
        #expect(ended == [app])
    }

    @Test func aProcessThatIsAlreadyGoneEndsTheLaunch() {
        let monitor = AppLaunchMonitor()
        var ended: [AppItem] = []
        monitor.onLaunchEnded = { ended.append($0) }
        monitor.launchRequested(app)
        // Above the highest process ID macOS hands out.
        monitor.launchCompleted(app, result: .launched(processIdentifier: 9_999_999))
        #expect(ended == [app])
    }

    @Test func aLaunchNobodyWaitsForIsNotReported() {
        let monitor = AppLaunchMonitor()
        var ended: [AppItem] = []
        monitor.onLaunchEnded = { ended.append($0) }
        monitor.launchRequested(app)
        monitor.stopWatching(app)
        monitor.launchCompleted(app, result: .failed)
        monitor.launchCompleted(app, result: .launched(processIdentifier: 9_999_999))
        #expect(ended.isEmpty)
    }
}
