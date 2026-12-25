import AppKit
import SwiftUI

extension View {
    /// Runs `refresh` when the view appears and each time OpenDock becomes the active app
    /// again: coming back from System Settings, say, where a permission may have just changed.
    func refreshesOnActivation(_ refresh: @escaping () -> Void) -> some View {
        // effect: macOS doesn't tell apps when these settings change, so they're read again on activation.
        task {
            refresh()
            for await _ in NotificationCenter.default.notifications(named: NSApplication.didBecomeActiveNotification) {
                refresh()
            }
        }
    }
}
