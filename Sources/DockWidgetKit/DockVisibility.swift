import SwiftUI

public extension View {
    /// Runs `work` while the dock is on screen: starts it when the dock shows and cancels it
    /// when the dock hides or the tile goes away. For a tile's polling, so that a hidden dock
    /// does nothing.
    ///
    /// ```swift
    /// .whileDockIsVisible { await monitor.autoRefresh() }
    /// ```
    func whileDockIsVisible(_ work: @escaping () async -> Void) -> some View {
        modifier(DockVisibilityTask(work: work))
    }
}

private struct DockVisibilityTask: ViewModifier {
    let work: () async -> Void

    @Environment(\.dockIsVisible) private var isVisible

    func body(content: Content) -> some View {
        // effect: polling is tied to the dock being on screen, not to anything the user does.
        content.task(id: isVisible) {
            if isVisible { await work() }
        }
    }
}
