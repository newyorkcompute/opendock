import DockCore
import Foundation
import Testing

@testable import SystemServices

/// How the dock learns whether the Trash is empty, with a fake folder and a fake Finder.
@MainActor
@Suite("Trash monitor")
struct TrashMonitorTests {
    private let folder = FileManager.default.temporaryDirectory
        .appendingPathComponent("opendock-tests-\(UUID().uuidString)", isDirectory: true)
    private let finder = FakeFinder()
    private let permission = FakePermission()

    /// A monitor that reads `names`, or can't look in the folder when they're nil.
    private func monitor(names: [String]?) -> TrashMonitor {
        TrashMonitor(
            url: folder,
            reader: { _ in
                guard let names else { throw CocoaError(.fileReadNoPermission) }
                return names
            }, scripts: finder, automation: permission)
    }

    @Test func aReadableTrashIsReadWithoutAskingFinder() async {
        let monitor = monitor(names: ["old.txt"])
        monitor.setMayAskFinder(true)
        #expect(!monitor.isKnown)
        monitor.refresh()
        await monitor.finishAskingFinder()
        #expect(monitor.isKnown)
        #expect(!monitor.isEmpty)
        #expect(finder.scripts.isEmpty)
    }

    @Test func findersOwnFilesDoNotCount() {
        let monitor = monitor(names: [".DS_Store", ".localized"])
        monitor.refresh()
        #expect(monitor.isKnown)
        #expect(monitor.isEmpty)
    }

    @Test func finderIsNotAskedBeforeItIsAllowed() async {
        finder.reply = "3\n"
        let monitor = monitor(names: nil)
        monitor.refresh()
        await monitor.finishAskingFinder()
        #expect(finder.scripts.isEmpty)
        #expect(!monitor.isKnown)

        monitor.start()
        defer { monitor.stop() }
        monitor.setMayAskFinder(true)
        await monitor.finishAskingFinder()
        #expect(finder.scripts == [TrashContents.countScript])
        #expect(monitor.isKnown)
        #expect(!monitor.isEmpty)
    }

    @Test func finderIsAskedOnceAtATime() async {
        finder.reply = "0"
        let monitor = monitor(names: nil)
        monitor.setMayAskFinder(true)
        monitor.refresh()
        monitor.refresh()
        await monitor.finishAskingFinder()
        #expect(finder.scripts.count == 1)
        #expect(monitor.isKnown)
        #expect(monitor.isEmpty)
    }

    @Test func aRefusalIsReportedWithoutAskingAgain() async {
        permission.current = .denied
        let monitor = monitor(names: nil)
        monitor.setMayAskFinder(true)
        monitor.refresh()
        await monitor.finishAskingFinder()
        #expect(monitor.finderAccessDenied)
        #expect(!monitor.isKnown)
        #expect(finder.scripts.isEmpty)
    }

    @Test func sayingNoToThePromptIsNoticedAndLaterForgiven() async {
        permission.current = .notDetermined
        finder.onRun = { [permission] in permission.current = .denied }
        let monitor = monitor(names: nil)
        monitor.setMayAskFinder(true)
        monitor.refresh()
        await monitor.finishAskingFinder()
        #expect(monitor.finderAccessDenied)
        #expect(!monitor.isKnown)

        permission.current = .granted
        finder.onRun = {}
        finder.reply = "2"
        monitor.refresh()
        await monitor.finishAskingFinder()
        #expect(!monitor.finderAccessDenied)
        #expect(monitor.isKnown)
    }

    @Test func aFinderThatDoesNotAnswerIsNotARefusal() async {
        let monitor = monitor(names: nil)
        monitor.setMayAskFinder(true)
        monitor.refresh()
        await monitor.finishAskingFinder()
        #expect(!monitor.isKnown)
        #expect(!monitor.finderAccessDenied)
    }

    @Test func emptyingAsksFinder() async {
        let monitor = monitor(names: ["old.txt"])
        monitor.empty()
        for _ in 0 ..< 100 where finder.scripts.isEmpty { await Task.yield() }
        #expect(finder.scripts == [TrashContents.emptyScript])
        #expect(permission.settingsOpened == 0)
    }

    @Test func emptyingAfterARefusalOpensSystemSettings() async {
        permission.current = .denied
        let monitor = monitor(names: ["old.txt"])
        monitor.empty()
        for _ in 0 ..< 20 { await Task.yield() }
        #expect(monitor.finderAccessDenied)
        #expect(permission.settingsOpened == 1)
        #expect(finder.scripts.isEmpty)
    }
}

@MainActor
private final class FakeFinder: AppleScriptRunner {
    var reply: String?
    var scripts: [String] = []
    var onRun: () -> Void = {}

    func run(_ script: String) async -> String? {
        scripts.append(script)
        onRun()
        return reply
    }
}

@MainActor
private final class FakePermission: FinderAutomationPermission {
    var current = FinderAutomationStatus.granted
    var settingsOpened = 0

    func status() -> FinderAutomationStatus { current }
    func openSystemSettings() { settingsOpened += 1 }
}
