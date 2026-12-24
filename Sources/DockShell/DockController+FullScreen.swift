import AppKit
import DockCore

/// Showing the dock over full-screen apps.
///
/// The panel joins every regular Space but no full-screen one, so a video or presentation
/// is never covered. Like Apple's Dock, it can still be called up there: holding the
/// pointer at the screen edge for `EdgeHold.duration` makes the panel join the full-screen
/// Space (`.fullScreenAuxiliary`) and slide in; it hides again, and leaves the Space, once
/// the pointer has left, whether or not auto-hide is on.
extension DockController {
    /// Whether the active Space on the dock's display belongs to a full-screen app.
    ///
    /// A panel that stays off those Spaces can't be on the active one. macOS 27 can show it
    /// there anyway, so the app in front is checked as well. While the panel is set aside
    /// that check is the only one that counts: an ordered-out panel's Space says nothing.
    var isOnFullScreenSpace: Bool {
        guard let panel, !isRevealedOverFullScreen else { return false }
        if !isSetAsideForFullScreen, !panel.isOnActiveSpace { return true }
        return frontAppFillsDockScreen
    }

    /// Whether the app in front is in full screen on the dock's display. The system's
    /// presentation options tell full screen from a zoomed window, which can have the same
    /// frame; the app's windows tell which display it's on.
    private var frontAppFillsDockScreen: Bool {
        guard NSApp.currentSystemPresentationOptions.contains(.fullScreen), let screen = targetScreen,
            let front = NSWorkspace.shared.frontmostApplication,
            let primary = NSScreen.screens.first,
            let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]]
        else { return false }
        // The window list's origin is the top left of the primary display. The top of the
        // window isn't compared: on a display with a notch it starts below it.
        let bottom = primary.frame.maxY - screen.frame.minY
        return list.contains { window in
            guard window[kCGWindowOwnerPID as String] as? pid_t == front.processIdentifier,
                window[kCGWindowLayer as String] as? Int == 0,
                let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                let frame = CGRect(dictionaryRepresentation: bounds)
            else { return false }
            return abs(frame.minX - screen.frame.minX) < 1 && abs(frame.maxX - screen.frame.maxX) < 1
                && abs(frame.maxY - bottom) < 1 && frame.height > screen.frame.height / 2
        }
    }

    /// With auto-hide off, takes the shown dock off a full-screen Space it would otherwise
    /// cover, and puts it back on a regular one. `shellState.isVisible` stays true meanwhile:
    /// the dock is still shown everywhere it belongs.
    private func updateSetAside() {
        guard let panel, !isRevealedOverFullScreen else { return }
        let wanted = shellState.isVisible && !store.settings.autoHide && isOnFullScreenSpace
        guard wanted != isSetAsideForFullScreen else { return }
        isSetAsideForFullScreen = wanted
        if wanted {
            panel.orderOut(nil)
        } else if shellState.isVisible {
            panel.orderFrontRegardless()
        }
    }

    /// Called by the root view's `onChange(of: settings.revealInFullScreen)`.
    func fullScreenRevealSettingChanged() {
        if !store.settings.revealInFullScreen {
            cancelEdgeHold()
            if isRevealedOverFullScreen { hide() }
        }
        updateEdgeMonitors()
    }

    // MARK: - Holding the pointer at the edge

    /// Feed the hold with where the pointer is; `atEdge` is only true on a full-screen Space.
    func edgeHoldChanged(atEdge: Bool) {
        guard atEdge || edgeHold.isHolding else { return }
        switch edgeHold.pointerMoved(atEdge: atEdge, now: ProcessInfo.processInfo.systemUptime) {
        case .began:
            edgeHoldTask?.cancel()
            edgeHoldTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(EdgeHold.duration))
                guard !Task.isCancelled, let self else { return }
                edgeHoldElapsed()
            }
        case .ended:
            edgeHoldTask?.cancel()
            edgeHoldTask = nil
        case .none:
            break
        }
    }

    private func edgeHoldElapsed() {
        defer { edgeHold.reset() }
        // Re-check the pointer: it may have left without a move event reaching us.
        guard let screen = targetScreen,
            DockPlacement.isAtRevealEdge(NSEvent.mouseLocation, of: screen.frame, edge: edge),
            edgeHold.isComplete(now: ProcessInfo.processInfo.systemUptime),
            store.settings.revealInFullScreen, isOnFullScreenSpace
        else { return }
        revealOverFullScreen()
    }

    func cancelEdgeHold() {
        edgeHoldTask?.cancel()
        edgeHoldTask = nil
        edgeHold.reset()
    }

    // MARK: - Joining and leaving the full-screen Space

    func revealOverFullScreen() {
        guard let panel, !isRevealedOverFullScreen else { return }
        isRevealedOverFullScreen = true
        isSetAsideForFullScreen = false
        panel.joinsFullScreenSpaces = true
        updateEdgeMonitors()
        if shellState.isVisible {
            // Auto-hide is off: the panel sits at its shown frame, which this Space never
            // displayed. Start from hidden so it slides in like an auto-hidden dock.
            shellState.isVisible = false
            panel.orderOut(nil)
        }
        reveal()
    }

    /// Take the panel back off the full-screen Space, if it had joined one, and put the dock
    /// back where the auto-hide setting wants it: off screen, or shown on the regular Spaces.
    /// Not animated; it's called once the dock has slid out or the Space has changed.
    func endFullScreenReveal() {
        guard isRevealedOverFullScreen, let panel else { return }
        isRevealedOverFullScreen = false
        panel.joinsFullScreenSpaces = false
        cancelScheduledHide()
        resetMagnification()
        if store.settings.autoHide {
            shellState.isVisible = false
            panel.orderOut(nil)
        } else {
            shellState.isVisible = true
            panel.alphaValue = 1
            applyFrame(animated: false)
            if isOnFullScreenSpace {
                isSetAsideForFullScreen = true
                panel.orderOut(nil)
            } else {
                panel.orderFrontRegardless()
            }
        }
        updateEdgeMonitors()
    }

    func observeSpaces() {
        // An app can go in or out of full screen a moment before or after its Space is the
        // active one, so both are watched.
        presentationObserver = NSApp.observe(\.currentSystemPresentationOptions) { [weak self] _, _ in
            Task { @MainActor in self?.fullScreenMayHaveChanged() }
        }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.activeSpaceChanged() }
        }
    }

    /// The dock revealed over a full-screen Space goes away with that Space, so leaving it
    /// (or swiping to another full-screen app) must not carry the panel along. And an
    /// auto-hidden dock that was out when a full-screen Space arrived can't be seen there;
    /// hide it so the edge hold can bring it back.
    private func activeSpaceChanged() {
        cancelEdgeHold()
        if isRevealedOverFullScreen {
            endFullScreenReveal()
        }
        fullScreenMayHaveChanged()
    }

    func fullScreenMayHaveChanged() {
        guard panel != nil, !isRevealedOverFullScreen else { return }
        if store.settings.autoHide, shellState.isVisible, isOnFullScreenSpace {
            hide()
        }
        updateSetAside()
        // Arriving on or leaving a full-screen Space decides whether the pointer is watched.
        updateEdgeMonitors()
    }
}
