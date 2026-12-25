import AppKit

/// Why the dock can't be seen although it's shown.
nonisolated struct DockObstructions: OptionSet, Sendable {
    let rawValue: Int

    /// The displays are asleep. The Mac itself may stay awake for hours like this.
    static let displaysAsleep = DockObstructions(rawValue: 1 << 0)
    /// Another user is logged in at the screen (fast user switching).
    static let sessionInactive = DockObstructions(rawValue: 1 << 1)
    /// macOS reports no part of the window on screen, as when a full-screen app has the display.
    static let covered = DockObstructions(rawValue: 1 << 2)
}

/// Noticing when nobody can see the dock, so widgets and badges stop refreshing. With
/// auto-hide off the dock always counts as shown, and would otherwise keep fetching and
/// polling behind a full-screen video or on a sleeping display.
extension DockController {
    func observeObstructions() {
        let workspace = NSWorkspace.shared.notificationCenter
        observe(NSWorkspace.screensDidSleepNotification, in: workspace) { $0.obstructions.insert(.displaysAsleep) }
        observe(NSWorkspace.screensDidWakeNotification, in: workspace) { $0.obstructions.remove(.displaysAsleep) }
        observe(NSWorkspace.sessionDidResignActiveNotification, in: workspace) {
            $0.obstructions.insert(.sessionInactive)
        }
        observe(NSWorkspace.sessionDidBecomeActiveNotification, in: workspace) {
            $0.obstructions.remove(.sessionInactive)
        }
        // Leaving a full-screen Space can also bring a new panel, whose first state may come
        // without a notification.
        let spaces = workspace.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkOcclusionSoon() }
        }
        obstructionObservers.append((workspace, spaces))
        // For any window, since the panel may be replaced; the handler looks at the current one.
        let token = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.occlusionMayHaveChanged() }
        }
        obstructionObservers.append((.default, token))
    }

    func removeObstructionObservers() {
        for observer in obstructionObservers { observer.center.removeObserver(observer.token) }
        obstructionObservers = []
        occlusionCheckTask?.cancel()
        shellState.obstructions = []
    }

    private func observe(
        _ name: Notification.Name, in center: NotificationCenter,
        change: @escaping @MainActor @Sendable (DockShellState) -> Void
    ) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                if let self { change(self.shellState) }
            }
        }
        obstructionObservers.append((center, token))
    }

    /// Look at the window itself once a change of Space is over.
    private func checkOcclusionSoon() {
        occlusionCheckTask?.cancel()
        occlusionCheckTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.occlusionMayHaveChanged()
        }
    }

    private func occlusionMayHaveChanged() {
        guard let panel, shellState.isVisible else { return }
        let isCovered = !panel.occlusionState.contains(.visible)
        guard isCovered != shellState.obstructions.contains(.covered) else { return }
        if isCovered {
            shellState.obstructions.insert(.covered)
        } else {
            shellState.obstructions.remove(.covered)
        }
    }
}
