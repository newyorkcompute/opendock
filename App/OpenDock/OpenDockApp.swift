import BuiltInWidgets
import DockCore
import DockShell
import DockWidgetKit
import SwiftUI
import SystemServices

@main
struct OpenDockApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("OpenDock", systemImage: "dock.rectangle") {
            MenuBarMenu(app: appDelegate)
                .environment(appDelegate.store)
                .environment(appDelegate.registry)
                .environment(appDelegate.profiles)
        }
        .menuBarExtraStyle(.menu)
    }
}

/// Owns the long-lived objects. Created once by SwiftUI at launch.
/// Observable because `dock` only exists after launch and the menu bar menu reads it.
@MainActor
@Observable
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = AppDelegate.loadStore()
    let registry = WidgetRegistry()
    let running = RunningAppsMonitor()
    /// Shared by the window list, click-to-minimize, minimized windows, and badges, so
    /// they agree on it.
    let accessibility = AccessibilityPermission()
    /// Thumbnails of minimized windows. Never requested except from Settings.
    let screenRecording = ScreenRecordingPermission()
    let minimizedWindows: MinimizedWindowMonitor
    let windows: AppWindowManager
    let badges: DockBadgeMonitor
    let launchAtLogin = LaunchAtLogin()
    let updates = SoftwareUpdater()
    let appleDock = AppleDockHider(backend: SystemAppleDockBackend())
    let focus = FocusModeMonitor(source: DoNotDisturbDatabase())
    private(set) var dock: DockController?
    @ObservationIgnored private var appliedHideAppleDock: Bool?
    @ObservationIgnored private var signalSources: [any DispatchSourceSignal] = []
    @ObservationIgnored private(set) lazy var profiles = ProfileSwitcher(store: store)
    @ObservationIgnored private lazy var focusProfiles = FocusProfileAutomation(
        store: store, monitor: focus, switcher: profiles)
    /// Keeps widgets with off-screen work (alarms, countdowns) in step with the layout.
    @ObservationIgnored private lazy var widgetPlacements = WidgetPlacementObserver(store: store, registry: registry)
    @ObservationIgnored private(set) lazy var hotKeys = GlobalHotKeys { [weak self] action in
        self?.hotKeyPressed(action)
    }

    @ObservationIgnored private lazy var settingsWindow = SettingsWindowController(
        store: store,
        registry: registry,
        launchAtLogin: launchAtLogin,
        accessibility: accessibility,
        screenRecording: screenRecording,
        profiles: profiles,
        focus: focus,
        hotKeys: hotKeys,
        updates: updates,
        showWelcome: ShowWelcomeAction { [weak self] in self?.showWelcome() }
    )
    @ObservationIgnored private lazy var welcomeWindow = WelcomeWindowController(
        store: store,
        launchAtLogin: launchAtLogin
    )

    override init() {
        windows = AppWindowManager(permission: accessibility)
        badges = DockBadgeMonitor(source: AccessibilityDockBadgeSource(), permission: accessibility)
        minimizedWindows = MinimizedWindowMonitor(accessibility: accessibility, screenRecording: screenRecording)
        super.init()
        registry.register(BuiltInWidgets.all)
    }

    private static func loadStore() -> DockStore {
        SupportDirectory.adoptLegacyFiles()
        return DockStore.load(
            from: .default(widgetSchemas: BuiltInWidgets.settingsSchemas), appleDock: AppleDockLayout.read())
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        updates.start()
        let dock = DockController(
            store: store,
            registry: registry,
            running: running,
            windows: windows,
            badges: badges,
            minimizedWindows: minimizedWindows,
            actions: DockActions(
                openSettings: { [weak self] in self?.showSettings() },
                quit: { NSApp.terminate(nil) }
            )
        )
        self.dock = dock
        profiles.dock = dock
        dock.start()
        syncAppleDock()
        syncHotKeys()
        focus.start()
        focusProfiles.start()
        widgetPlacements.start()
        terminateOnSignals()
        if store.needsWelcome { showWelcome() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.saveNow()
        appleDock.restore()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    /// Brings the Settings window to the front, optionally switching to `tab`.
    func showSettings(_ tab: SettingsTab? = nil) {
        settingsWindow.show(tab)
    }

    func showWelcome() {
        welcomeWindow.show()
    }

    /// Hides or restores Apple's Dock to match the setting, now and whenever it changes
    /// (including through Import and Reset). At launch this also restores Apple's Dock
    /// if a previous run was killed while hiding it.
    private func syncAppleDock() {
        let hide = withObservationTracking {
            store.settings.hideAppleDock
        } onChange: { [weak self] in
            guard let self else { return }
            Task { @MainActor [weak self] in self?.syncAppleDock() }
        }
        guard hide != appliedHideAppleDock else { return }
        appliedHideAppleDock = hide
        appleDock.apply(hide: hide)
    }

    private enum HotKeyAction {
        static let nextProfile = "nextProfile"
        static let previousProfile = "previousProfile"
        static let keyboardNavigation = "keyboardNavigation"
    }

    /// Registers the global shortcuts, now and whenever they change.
    private func syncHotKeys() {
        let (next, previous, keyboard) = withObservationTracking {
            (
                store.settings.nextProfileHotKey, store.settings.previousProfileHotKey,
                store.settings.keyboardNavigationHotKey
            )
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in self?.syncHotKeys() }
        }
        var shortcuts: [String: HotKey] = [:]
        if let next, next.isValidGlobalShortcut { shortcuts[HotKeyAction.nextProfile] = next }
        if let previous, previous.isValidGlobalShortcut { shortcuts[HotKeyAction.previousProfile] = previous }
        if let keyboard, keyboard.isValidGlobalShortcut { shortcuts[HotKeyAction.keyboardNavigation] = keyboard }
        hotKeys.update(shortcuts)
    }

    private func hotKeyPressed(_ action: String) {
        switch action {
        case HotKeyAction.nextProfile: profiles.step(by: 1)
        case HotKeyAction.previousProfile: profiles.step(by: -1)
        case HotKeyAction.keyboardNavigation: dock?.toggleKeyboardNavigation()
        default: break
        }
    }

    /// Quits through `applicationWillTerminate` on `kill`, Ctrl-C, or a closed terminal,
    /// so Apple's Dock gets restored. Only SIGKILL and crashes skip it; the next launch
    /// cleans up after those.
    private func terminateOnSignals() {
        signalSources = [SIGTERM, SIGINT, SIGHUP].map { signalNumber in
            signal(signalNumber, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: signalNumber, queue: .main)
            source.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
            source.resume()
            return source
        }
    }
}
