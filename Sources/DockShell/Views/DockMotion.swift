import DockCore
import QuartzCore
import SwiftUI

/// The dock's curve for things that arrive or leave: most of the way there at once, then a
/// gentle landing. SwiftUI's and AppKit's own ease-outs start slower.
private nonisolated enum DockEaseOut {
    static let start = (x: 0.23, y: 1.0)
    static let end = (x: 0.32, y: 1.0)
}

extension Animation {
    static func dockEaseOut(duration: TimeInterval) -> Animation {
        .timingCurve(DockEaseOut.start.x, DockEaseOut.start.y, DockEaseOut.end.x, DockEaseOut.end.y, duration: duration)
    }
}

extension CAMediaTimingFunction {
    /// `Animation.dockEaseOut`, for the window's slides.
    static var dockEaseOut: CAMediaTimingFunction {
        CAMediaTimingFunction(
            controlPoints: Float(DockEaseOut.start.x), Float(DockEaseOut.start.y), Float(DockEaseOut.end.x),
            Float(DockEaseOut.end.y))
    }
}

extension View {
    /// Darkens the view while the mouse button is down on `id`, like an icon in Apple's Dock.
    func dockPressFeedback(_ id: DockRowItemID) -> some View {
        modifier(DockPressFeedback(id: id))
    }
}

/// Dark at once, so the click is felt, then fading back. Nothing moves, so it's the same with
/// Reduce Motion on.
private struct DockPressFeedback: ViewModifier {
    let id: DockRowItemID

    @Environment(DockShellState.self) private var shellState

    func body(content: Content) -> some View {
        let isPressed = shellState.highlightedItemID == id
        content
            .animation(isPressed ? nil : .dockEaseOut(duration: 0.16)) { icon in
                icon.brightness(isPressed ? -0.25 : 0)
            }
    }
}
