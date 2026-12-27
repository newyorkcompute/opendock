import AppKit
import DockCore
import DockWidgetKit
import SwiftUI
import SystemServices
import os

/// Owns the dock window: creates it, keeps it sized to its content, pins it to the
/// screen edge, and runs the auto-hide state machine.
///
/// Usage from the app:
/// ```swift
/// let controller = DockController(
///     store: store, registry: registry, running: running, windows: windows, badges: badges,
///     minimizedWindows: minimizedWindows, actions: actions)
/// controller.start()
/// ```
@MainActor
public final class DockController {
    public let store: DockStore
    public let registry: WidgetRegistry
    public let running: RunningAppsMonitor
    /// Windows for app menus and click-to-minimize.
    public let windows: AppWindowManager
    public let badges: DockBadgeMonitor
    /// Minimized windows shown before the Trash. Started and stopped with the setting.
    public let minimizedWindows: MinimizedWindowMonitor
    public let shellState = DockShellState()
    public var actions: DockActions

    private(set) var panel: DockPanel?
    private(set) var hostingView: NSView?
    private var contentSize: CGSize = .zero

    /// The screen the dock is on. Resolved from the display setting by `updateScreen`
    /// whenever displays or the setting change, rather than on every pointer move.
    private(set) var targetScreen: NSScreen?
    private var screenObservers: [any NSObjectProtocol] = []
    private var workspaceObservers: [any NSObjectProtocol] = []
    /// While the dock follows the active display: notices focus moving to a window on
    /// another display, which doesn't activate a different app.
    private var activeDisplayMonitor: Any?
    /// Re-checks the screen once a burst of display changes (wake, hot-plug) has settled.
    private var settleTask: Task<Void, Never>?
    private var menuObservers: [any NSObjectProtocol] = []
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    /// Watches the pointer while it's over the dock, to notice it leaving through a
    /// transparent part of the window (where the window itself gets no events).
    var hoverMonitor: Any?
    /// Watches right-clicks and control-clicks on the dock (see `installContextClickMonitor`).
    var contextClickMonitor: Any?
    /// Watches for clicks in other apps while a popover is open (see `watchOutsideClicks`).
    private var outsideClickMonitor: Any?
    private var hideTask: Task<Void, Never>?
    /// Counts slides on and off screen, so one that was overtaken by another doesn't act
    /// when it finishes.
    private var slideSerial = 0
    /// Times the pointer resting at the edge of a full-screen Space, which reveals the dock
    /// there (see `DockController+FullScreen.swift`).
    var edgeHold = EdgeHold()
    var edgeHoldTask: Task<Void, Never>?
    /// True while the panel has joined a full-screen Space to show the dock over it.
    var isRevealedOverFullScreen = false
    /// True from when the dock has gone from a full-screen Space it was called up on until
    /// that Space is left. The panel stays ordered out meanwhile.
    var hasLeftFullScreenReveal = false
    var spaceObserver: (any NSObjectProtocol)?
    /// Checks for a full-screen Space again once a change of Space has settled.
    var spaceSettleTask: Task<Void, Never>?
    private var trackingProxy: TrackingProxy?
    /// Set by `revealAndHold()`; cleared when the pointer enters the dock.
    var holdUntilPointerEnters = false
    /// Watches scrolling on the dock, which can switch profiles (see `ProfileScrollGesture`).
    var scrollMonitor: Any?
    var profileScrollGesture = ProfileScrollGesture()
    /// While a profile switch animates, the window stays at least this big, so the outgoing
    /// row isn't cut off when the new one is narrower.
    private var frameHold: CGSize?
    private var frameHoldTask: Task<Void, Never>?
    var profileBannerTask: Task<Void, Never>?
    /// Tells when apps launched from the dock are up, so their icons stop bouncing.
    let launchMonitor = AppLaunchMonitor()
    /// Tells which app the user switched to, for the recent apps section.
    let activationMonitor = AppActivationMonitor()
    /// Whether the Trash is empty, for the Trash item at the end of the dock.
    let trash = TrashMonitor()
    /// Clears the next bounce to finish, once it has landed.
    var launchBounceTask: Task<Void, Never>?
    /// Follows a row item dragged off the dock, and shows the poof when it's let go
    /// (see `DockController+DragOff.swift`). Up only during such a drag.
    var dragOffOverlay: DragOffOverlayPanel?
    /// The keyboard's selection while it controls the dock (see `DockController+Keyboard`).
    var keyboard = DockKeyboardNavigation<DockRowItemID>()
    /// Key presses, and the clicks that end keyboard control. Installed only while it's on.
    var keyboardMonitors: [Any] = []
    var keyboardObservers: [any NSObjectProtocol] = []
    var popoverRequestSerial = 0
    /// Notices the app becoming active, so a permission granted in System Settings starts
    /// the minimized windows without a timer. Installed for the life of the panel.
    var activationObserver: (any NSObjectProtocol)?
    /// Notice what hides the dock from view (see `DockController+Obstructions.swift`).
    var obstructionObservers: [(center: NotificationCenter, token: any NSObjectProtocol)] = []
    var occlusionCheckTask: Task<Void, Never>?

    private let log = Logger(subsystem: "com.newyorkcompute.opendock", category: "DockController")

    public init(
        store: DockStore,
        registry: WidgetRegistry,
        running: RunningAppsMonitor,
        windows: AppWindowManager,
        badges: DockBadgeMonitor,
        minimizedWindows: MinimizedWindowMonitor,
        actions: DockActions = .noop
    ) {
        self.store = store
        self.registry = registry
        self.running = running
        self.windows = windows
        self.badges = badges
        self.minimizedWindows = minimizedWindows
        self.actions = actions
    }

    // MARK: - Lifecycle

    public func start() {
        guard panel == nil else { return }

        let panel = DockPanel()
        let root = DockRootView(controller: self)
            .environment(store)
            .environment(registry)
            .environment(running)
            .environment(badges)
            .environment(trash)
            .environment(shellState)
            .environment(minimizedWindows.accessibility)
            .environment(minimizedWindows.screenRecording)
        let hosting = DockHostingView(rootView: root)
        hosting.sizingOptions = []
        hosting.translatesAutoresizingMaskIntoConstraints = true
        hosting.autoresizingMask = [.width, .height]
        hosting.dropHandler = self
        hosting.registerForDraggedTypes([.fileURL, .string])
        panel.contentView = hosting

        self.panel = panel
        hostingView = hosting

        installTrackingArea()
        targetScreen = resolveScreen()
        observeScreens()
        updateActiveDisplayMonitor()
        observeMenus()

        // Initial frame is placed once SwiftUI reports its size (see contentSizeChanged).
        if store.settings.autoHide {
            shellState.isVisible = false
        } else {
            panel.orderFrontRegardless()
        }
        updateEdgeMonitors()
        observeSpaces()
        observeObstructions()

        installContextClickMonitor()
        installScrollMonitor()
        observeActivationForMinimizedWindows()
        launchMonitor.onLaunchEnded = { [weak self] app in self?.launchEnded(app) }
    }

    public func stop() {
        hideTask?.cancel()
        cancelEdgeHold()
        isRevealedOverFullScreen = false
        hasLeftFullScreenReveal = false
        settleTask?.cancel()
        frameHoldTask?.cancel()
        profileBannerTask?.cancel()
        launchBounceTask?.cancel()
        launchMonitor.onLaunchEnded = nil
        activationMonitor.onActivate = nil
        trash.stop()
        badges.isDockVisible = false
        _ = keyboard.end()
        shellState.keyboardSelection = nil
        removeKeyboardMonitors()
        removeScrollMonitor()
        removeEdgeMonitors()
        removeHoverMonitor()
        watchOutsideClicks(false)
        screenObservers.forEach(NotificationCenter.default.removeObserver)
        screenObservers = []
        workspaceObservers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        workspaceObservers = []
        if let activeDisplayMonitor { NSEvent.removeMonitor(activeDisplayMonitor) }
        activeDisplayMonitor = nil
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        spaceObserver = nil
        spaceSettleTask?.cancel()
        menuObservers.forEach(NotificationCenter.default.removeObserver)
        menuObservers = []
        removeContextClickMonitor()
        if let activationObserver { NotificationCenter.default.removeObserver(activationObserver) }
        activationObserver = nil
        removeObstructionObservers()
        minimizedWindows.stop()
        dismissDragOffOverlay()
        panel?.orderOut(nil)
        panel = nil
        hostingView = nil
    }

    /// Move the dock's content to a new panel, for when the old one can't be put right (see
    /// `DockPanel.joinFullScreenSpaces`). The caller places it and orders it in.
    func replacePanel(hosting: NSView) -> DockPanel {
        let old = panel
        old?.orderOut(nil)
        old?.contentView = nil
        let new = DockPanel()
        if let old { new.setFrame(old.frame, display: false) }
        new.contentView = hosting
        panel = new
        old?.close()
        return new
    }

    // MARK: - Geometry

    /// Called by the root view whenever its natural size changes.
    func contentSizeChanged(_ size: CGSize) {
        guard size != contentSize, size.width > 0, size.height > 0 else { return }
        contentSize = size
        applyFrame(animated: false)
        fitIconSize()
    }

    /// The user's settings with the icon size the dock is really using: smaller than theirs
    /// while the row wouldn't fit the display. Anything that measures or draws the dock
    /// uses this one.
    var fittedSettings: DockSettings {
        var settings = store.settings
        if let fitted = shellState.fittedIconSize {
            settings.iconSize = min(settings.iconSize, fitted)
        }
        return settings
    }

    /// Shrinks the icons when the row, magnified, is longer than the display, and lets them grow back
    /// when there's room (see `DockFit`). Runs after each layout that changed the dock's
    /// size, and when the display changes.
    private func fitIconSize() {
        // A profile switch lays out the old and new rows together; wait for it to finish.
        guard frameHold == nil, let screen = targetScreen else { return }
        let metrics = DockRowMetrics(settings: fittedSettings)
        let slots = shellState.geometry.restingSlots.map {
            DockMagnification.Slot(width: $0.width, growth: $0.growth)
        }
        let row = DockFit.rowLength(slots, peakScale: metrics.peakScale, radius: metrics.radius)
        guard row > 0 else { return }
        let fitted = DockFit.iconSize(
            current: metrics.iconSize,
            preferred: store.settings.iconSize,
            length: row - metrics.spacing + 2 * metrics.endPadding,
            available: metrics.axis.length(of: screen.visibleFrame.size) - 2 * metrics.edgeInset
        )
        guard fitted != metrics.iconSize else { return }
        if shellState.fittedIconSize == nil {
            shellState.fittedIconSize = fitted
        } else {
            animateIfMotionAllowed(.dockRunningApps) { shellState.fittedIconSize = fitted }
        }
    }

    /// Called by the root view's `onChange(of: settings.iconSize)`. While the icons are at a
    /// fitted size, a bigger choice alone doesn't change the layout, so nothing else would
    /// check whether there's room for it.
    func iconSizeSettingChanged(from old: Double) {
        guard let fitted = shellState.fittedIconSize, min(old, fitted) == fittedSettings.iconSize else { return }
        fitIconSize()
    }

    /// How much of the display's edge the dock's window can cover.
    var visibleLength: CGFloat {
        targetScreen.map { edge.axis.length(of: $0.visibleFrame.size) } ?? .infinity
    }

    /// Keep the window from shrinking for `duration`, then fit it to the content again.
    func holdFrameSize(for duration: Duration) {
        let held = frameHold ?? contentSize
        frameHold = CGSize(width: max(held.width, contentSize.width), height: max(held.height, contentSize.height))
        frameHoldTask?.cancel()
        frameHoldTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard let self, !Task.isCancelled else { return }
            frameHold = nil
            applyFrame(animated: false)
            fitIconSize()
        }
    }

    private var frameSize: CGSize {
        guard let frameHold else { return contentSize }
        return CGSize(width: max(frameHold.width, contentSize.width), height: max(frameHold.height, contentSize.height))
    }

    /// The screen edge the dock is on.
    var edge: DockSettings.Edge { store.settings.edge }

    /// Frame for the panel when fully shown. The window reaches the screen edge so the
    /// strip between it and the dock still counts as "over the dock"; the layout insets
    /// the surface.
    private func shownFrame(on screen: NSScreen) -> NSRect {
        DockPlacement.shownFrame(contentSize: frameSize, visibleFrame: screen.visibleFrame, edge: edge)
    }

    /// Frame for the panel when hidden: just past the dock's edge of the screen, or where it
    /// is when shown if another display is there.
    private func hiddenFrame(on screen: NSScreen) -> NSRect {
        DockPlacement.hiddenFrame(
            contentSize: frameSize, on: screen.placementScreen, edge: edge,
            among: NSScreen.screens.map(\.placementScreen))
    }

    /// Zero when Reduce Motion is on, so a slide still runs its completion handler
    /// and just finishes immediately.
    func dockMotionDuration(_ duration: TimeInterval) -> TimeInterval {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : duration
    }

    /// Runs `changes` inside `animation`, or immediately when Reduce Motion is on.
    func animateIfMotionAllowed(_ animation: Animation, changes: () -> Void) {
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            changes()
        } else {
            withAnimation(animation, changes)
        }
    }

    func applyFrame(animated: Bool) {
        guard let panel, let screen = targetScreen else { return }
        let frame = shellState.isVisible ? shownFrame(on: screen) : hiddenFrame(on: screen)
        if animated {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = self.dockMotionDuration(0.22)
                context.timingFunction = .dockEaseOut
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
    }

    // MARK: - Displays

    /// The screen the display setting picks right now.
    private func resolveScreen() -> NSScreen? {
        let screens = NSScreen.screens
        let activeIndex = NSScreen.main.flatMap { main in screens.firstIndex { $0 == main } }
        let index = DockPlacement.screenIndex(
            for: store.settings.display,
            in: screens.map(\.placementScreen),
            activeIndex: activeIndex
        )
        return index.map { screens[$0] }
    }

    /// Re-resolve the dock's screen and move the dock there. With `force` false the
    /// frame is only reapplied if the screen changed, so frequent checks (clicks, app
    /// switches) don't disturb a running slide animation.
    private func updateScreen(force: Bool) {
        guard panel != nil else { return }
        let old = targetScreen
        let new = resolveScreen()
        targetScreen = new
        let moved = old?.frame != new?.frame || old?.visibleFrame != new?.visibleFrame
        guard moved || force else { return }
        defer { fitIconSize() }
        if moved {
            log.debug(
                "dock screen: \(new?.localizedName ?? "none", privacy: .public) \(String(describing: new?.frame), privacy: .public)"
            )
            // Hover state refers to where the dock used to be.
            resetMagnification()
            // Another display has its own Space.
            leftFullScreenSpace()
            // The new display may be showing a full-screen Space.
            updateEdgeMonitors()
        }
        applyFrame(animated: false)
        if moved, shellState.isVisible, store.settings.autoHide {
            scheduleHide()
        }
    }

    /// Update now, and again once things settle: after wake or hot-plug the display list
    /// and visible frames can arrive in several steps.
    private func screensMayHaveChanged(force: Bool) {
        updateScreen(force: force)
        settleTask?.cancel()
        settleTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.updateScreen(force: force)
        }
    }

    /// Called by the root view's `onChange(of: settings.display)`.
    func displaySettingChanged() {
        updateActiveDisplayMonitor()
        updateScreen(force: true)
    }

    /// Called by the root view's `onChange(of: settings.edge)`. The layout turns to run
    /// along the new edge and reports its new size, which places the window there; this
    /// moves it right away in case the size happens not to change, and drops hover state
    /// that refers to the old edge.
    func edgeSettingChanged() {
        resetMagnification()
        applyFrame(animated: false)
    }

    private func observeScreens() {
        // Resolution, arrangement, main display, and displays being added or removed.
        screenObservers = [
            NotificationCenter.default.addObserver(
                forName: NSApplication.didChangeScreenParametersNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.screensMayHaveChanged(force: true) }
            }
        ]

        let workspace = NSWorkspace.shared.notificationCenter
        let forced: [Notification.Name] = [
            NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification,
        ]
        // These move the active menu bar to another display.
        let focus: [Notification.Name] = [
            NSWorkspace.didActivateApplicationNotification,
            NSWorkspace.activeSpaceDidChangeNotification,
        ]
        workspaceObservers =
            forced.map { name in
                workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated { self?.screensMayHaveChanged(force: true) }
                }
            }
            + focus.map { name in
                workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self, self.store.settings.display == .active else { return }
                        self.screensMayHaveChanged(force: false)
                    }
                }
            }
    }

    private func updateActiveDisplayMonitor() {
        let wanted = store.settings.display == .active
        if wanted, activeDisplayMonitor == nil {
            let handler: @Sendable (NSEvent) -> Void = { [weak self] _ in
                MainActor.assumeIsolated { self?.screensMayHaveChanged(force: false) }
            }
            activeDisplayMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseUp], handler: handler)
        } else if !wanted, let monitor = activeDisplayMonitor {
            NSEvent.removeMonitor(monitor)
            activeDisplayMonitor = nil
        }
    }

    /// An open menu (an item's context menu, or the menu bar menu) counts as an
    /// interaction: the dock holds its magnification and stays up until it closes, and
    /// the label gets out of the menu's way, as in Apple's Dock.
    private func observeMenus() {
        let center = NotificationCenter.default
        menuObservers = [
            center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main) {
                [weak self] _ in
                MainActor.assumeIsolated {
                    self?.shellState.hoveredItemID = nil
                    self?.noteRelease()
                    self?.shellState.beginInteraction()
                }
            },
            center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.shellState.endInteraction() }
            },
        ]
    }

    // MARK: - Auto-hide

    /// Called by the root view's `onChange(of: settings.autoHide)`.
    func autoHideSettingChanged(_ enabled: Bool) {
        endFullScreenReveal()
        updateEdgeMonitors()
        if enabled {
            scheduleHide()
        } else {
            hideTask?.cancel()
            reveal()
        }
    }

    /// With auto-hide on, hiding is the normal state. Revealed over a full-screen Space, the
    /// dock hides the same way when the pointer leaves, whatever the setting.
    var hidesWhenPointerLeaves: Bool { store.settings.autoHide || isRevealedOverFullScreen }

    public var isVisible: Bool { shellState.isVisible }

    /// Slide the dock on screen.
    public func reveal() {
        guard let panel, let screen = targetScreen else { return }
        hideTask?.cancel()
        guard !shellState.isVisible else { return }
        guard !hasLeftFullScreenReveal else {
            // The panel can't go back in on this Space without staying there. The dock is
            // shown once it's left.
            shellState.isVisible = true
            return
        }
        // Called back while still sliding out, the dock turns around from where it is.
        if !panel.isVisible {
            panel.setFrame(hiddenFrame(on: screen), display: false)
            panel.alphaValue = 0
        }
        panel.orderFrontRegardless()
        shellState.isVisible = true
        slideSerial += 1
        let slide = slideSerial
        NSAnimationContext.runAnimationGroup(
            { context in
                context.duration = self.dockMotionDuration(0.22)
                context.timingFunction = .dockEaseOut
                panel.animator().setFrame(shownFrame(on: screen), display: true)
                panel.animator().alphaValue = 1
            },
            completionHandler: {
                // The dock slid in under a pointer that may not move again for a while
                // (it's resting on the edge that revealed it); magnify without waiting.
                MainActor.assumeIsolated {
                    guard slide == self.slideSerial, self.shellState.isVisible else { return }
                    self.settleAfterSlide()
                    self.pointerMoved(to: self.layoutPoint(fromScreen: NSEvent.mouseLocation))
                }
            })
    }

    /// Reveal and keep the dock on screen until the pointer has entered it once.
    /// Used by explicit "Show Dock" commands, where hiding again after the delay
    /// (because the pointer happens to be elsewhere) would feel broken.
    public func revealAndHold() {
        holdUntilPointerEnters = true
        reveal()
    }

    /// Slide the dock off screen (with auto-hide on, or while revealed over a full-screen Space).
    public func hide() {
        holdUntilPointerEnters = false
        guard let panel, let screen = targetScreen, shellState.isVisible else { return }
        // A reorder dragged off the dock may still come back; it's held up until it ends.
        guard !shellState.isInteracting, shellState.draggingRowID == nil else { return }
        shellState.isVisible = false
        resetMagnification()
        slideSerial += 1
        let slide = slideSerial
        NSAnimationContext.runAnimationGroup(
            { context in
                context.duration = self.dockMotionDuration(0.2)
                context.timingFunction = .dockEaseOut
                panel.animator().setFrame(self.hiddenFrame(on: screen), display: true)
                panel.animator().alphaValue = 0
            },
            completionHandler: {
                MainActor.assumeIsolated {
                    guard slide == self.slideSerial else { return }
                    guard !self.shellState.isVisible else {
                        // Leaving a full-screen Space put the dock back on screen meanwhile.
                        self.settleAfterSlide()
                        return
                    }
                    panel.orderOut(nil)
                    self.endFullScreenReveal()
                }
            })
    }

    /// Put the shown dock exactly where it belongs once a slide is over. The slide was headed
    /// for the frame that was right when it began; the dock may have changed size or display
    /// since.
    private func settleAfterSlide() {
        applyFrame(animated: false)
        panel?.alphaValue = 1
    }

    /// Start the countdown to hide, after the auto-hide delay unless `delay` (in seconds)
    /// says otherwise. Cancelled if the pointer comes back. Not while the keyboard is in
    /// control: the dock stays up until that ends.
    func scheduleHide(after delay: Double? = nil) {
        guard hidesWhenPointerLeaves, !holdUntilPointerEnters, !keyboard.isActive else { return }
        hideTask?.cancel()
        let delay = delay ?? store.settings.autoHideDelay
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self else { return }
            if pointerIsOverDock || pointerIsAtRevealEdge {
                scheduleHide()
                return
            }
            hide()
        }
    }

    func cancelScheduledHide() {
        hideTask?.cancel()
    }

    /// A click in another app closes the dock's popovers. AppKit doesn't always do that for an
    /// app that isn't the active one, which the dock never is, and an open popover keeps the
    /// dock from hiding.
    func watchOutsideClicks(_ wanted: Bool) {
        if wanted, outsideClickMonitor == nil {
            let handler: @Sendable (NSEvent) -> Void = { [weak self] _ in
                MainActor.assumeIsolated { self?.shellState.popoverDismissals += 1 }
            }
            outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(
                matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown], handler: handler)
        } else if !wanted, let monitor = outsideClickMonitor {
            NSEvent.removeMonitor(monitor)
            outsideClickMonitor = nil
        }
    }

    /// Called when an interaction (popover/menu) ends; re-arm hiding if the pointer left.
    func interactionEnded() {
        if keyboard.isActive {
            // The popover or menu took the keyboard; the selection takes it back.
            keyboardInteractionEnded()
            return
        }
        guard !pointerIsOverDock else {
            // Hover events stopped while the menu or popover was open; pick up from here.
            pointerMoved(to: layoutPoint(fromScreen: NSEvent.mouseLocation))
            return
        }
        pointerLeftDock()
        scheduleHide()
    }

    /// True when the pointer is over the dock *or* in the strip between the dock and
    /// the screen edge. Without the strip, a pointer resting on the very edge of the
    /// screen (where it revealed the dock) would count as "outside" and hide it again.
    var pointerIsOverDock: Bool {
        guard let panel, panel.isVisible, let screen = targetScreen else { return false }
        // The window is larger than the dock (room for magnification), so use the
        // dock's own hit zone once the layout has produced one.
        let zone = (hitZoneOnScreen ?? panel.frame).insetBy(dx: -4, dy: -4)
        return DockPlacement.reachingScreenEdge(zone, of: screen.frame, edge: edge).contains(NSEvent.mouseLocation)
    }

    /// True when the pointer is on the edge that reveals the dock, anywhere along it. The dock
    /// stays up meanwhile: past the dock's ends it would otherwise hide, and be revealed again
    /// by the next move, over and over.
    private var pointerIsAtRevealEdge: Bool {
        guard let screen = targetScreen else { return false }
        return DockPlacement.isAtRevealEdge(NSEvent.mouseLocation, of: screen.frame, edge: edge)
    }

    /// The pointer is watched everywhere while there's an edge that can reveal the dock:
    /// always with auto-hide on; otherwise only on a full-screen Space (where the dock isn't
    /// shown and the edge can call it up), and while it's revealed over one, so it can be
    /// seen to leave. On a regular Space with auto-hide off, nothing watches the pointer.
    /// Checked again whenever a setting or the Space changes.
    func updateEdgeMonitors() {
        let wanted =
            store.settings.autoHide || isRevealedOverFullScreen
            || (store.settings.revealInFullScreen && isOnFullScreenSpace)
        if wanted {
            if globalMouseMonitor == nil { installEdgeMonitors() }
        } else {
            removeEdgeMonitors()
        }
    }

    private func installEdgeMonitors() {
        removeEdgeMonitors()
        log.debug("installing edge monitors")
        let handler: @Sendable (NSEvent) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.pointerMoved() }
        }
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged], handler: handler)
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.mouseMoved]) { event in
            handler(event)
            return event
        }
    }

    private func removeEdgeMonitors() {
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        globalMouseMonitor = nil
        localMouseMonitor = nil
    }

    private func pointerMoved() {
        guard let screen = targetScreen else { return }
        let location = NSEvent.mouseLocation
        if shellState.isVisible, hidesWhenPointerLeaves {
            if !pointerIsOverDock, !pointerIsAtRevealEdge, hideTask == nil || hideTask?.isCancelled == true {
                scheduleHide()
            }
            return
        }
        // Hidden, or shown without auto-hide (which a full-screen Space doesn't display):
        // the dock's edge of its screen reveals it. On a full-screen Space the pointer has
        // to stay there a moment; elsewhere only an auto-hidden dock has anything to show.
        let atEdge = DockPlacement.isAtRevealEdge(location, of: screen.frame, edge: edge)
        if atEdge, isOnFullScreenSpace {
            // Only the hold brings the dock up here; an auto-hidden dock revealed the usual
            // way wouldn't be displayed on this Space, and would only hide again.
            if store.settings.revealInFullScreen { edgeHoldChanged(atEdge: true) }
        } else {
            edgeHoldChanged(atEdge: false)
            if atEdge, store.settings.autoHide { reveal() }
        }
    }

    // MARK: - Tracking

    private func installTrackingArea() {
        guard let hostingView else { return }
        let proxy = TrackingProxy(controller: self)
        trackingProxy = proxy // NSTrackingArea does not retain its owner
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: proxy,
            userInfo: nil
        )
        hostingView.addTrackingArea(area)
    }

    /// NSTrackingArea wants a responder as owner; this forwards to the controller.
    private final class TrackingProxy: NSResponder {
        unowned let controller: DockController
        init(controller: DockController) {
            self.controller = controller
            super.init()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("unsupported") }

        override func mouseEntered(with event: NSEvent) {
            MainActor.assumeIsolated {
                guard controller.pointerIsOverDock else { return }
                controller.holdUntilPointerEnters = false
                controller.cancelScheduledHide()
            }
        }

        override func mouseExited(with event: NSEvent) {
            MainActor.assumeIsolated { controller.scheduleHide() }
        }
    }

    // MARK: - Panel presentation helpers

    /// Activates the app briefly so standard panels (open/save) can take focus.
    func presentingSystemPanel<T>(_ body: () -> T) -> T {
        shellState.beginInteraction()
        NSApp.activate()
        defer {
            shellState.endInteraction()
            interactionEnded()
        }
        return body()
    }
}
