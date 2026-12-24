import Foundation

/// Picks an icon size that keeps the whole dock on its display, like Apple's Dock, which
/// shrinks once it's as long as the screen. The size the user chose is the most it gets.
///
/// How long the row is at another size isn't known until it's laid out (widget text stops
/// shrinking at a readable size, for one), so this is asked again after each layout, and
/// settles because a row never shrinks by more, or grows by more, than its icons do.
public enum DockFit {
    /// Icons don't get smaller than this. A row too long even then runs past the display's
    /// ends, evenly on both sides.
    public static let minimumIconSize: Double = 24
    /// Aim a little short of the limit, so a clock gaining a digit doesn't resize the dock.
    static let slack = 0.98

    /// The icon size to use next; `current` when it already fits well.
    ///
    /// - Parameters:
    ///   - current: The icon size the row was laid out with.
    ///   - preferred: The user's icon size.
    ///   - length: The dock's length along its edge at `current` (see `rowLength`).
    ///   - available: How long the dock may be.
    public static func iconSize(current: Double, preferred: Double, length: Double, available: Double) -> Double {
        guard current > 0, length > 0, available > 0 else { return current }
        if current > preferred { return preferred }
        let fitting = (current * slack * available / length).rounded(.down)
        if length > available {
            return min(current, max(fitting, minimumIconSize))
        }
        // Growing by a single point isn't worth moving everything for, except to get back
        // to the size the user asked for.
        let target = min(fitting, preferred)
        return target >= current + 2 || (target == preferred && target > current) ? target : current
    }

    /// The length to allow for a row centered on its display, so that neither end leaves the
    /// display wherever the pointer magnifies it.
    public static func rowLength(_ slots: [DockMagnification.Slot], peakScale: Double, radius: Double) -> Double {
        let overhang = DockMagnification.maximumOverhang(slots, peakScale: peakScale, radius: radius)
        return slots.reduce(0) { $0 + $1.width } + 2 * max(overhang.leading, overhang.trailing)
    }
}
