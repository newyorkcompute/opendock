import Foundation

/// One month of a small calendar: where its days go in a grid of weeks, and which is today.
public struct CalendarMonth: Equatable, Sendable {
    /// The first moment of the month, in the calendar's time zone.
    public let start: Date
    /// Day numbers in rows of seven that begin on the calendar's first weekday, with nil where
    /// there's no day. Always six rows, so every month takes the same space.
    public let cells: [Int?]
    /// Today's day number, or nil in any month but the current one.
    public let today: Int?

    /// - Parameter offset: Months from the one `now` is in: -1 is the month before, 1 the month after.
    public init(offset: Int, from now: Date, calendar: Calendar) {
        // Counted from the first of the month, which every month has (unlike the 31st).
        let current = calendar.dateInterval(of: .month, for: now)?.start ?? now
        start = calendar.date(byAdding: .month, value: offset, to: current) ?? current
        let days = calendar.range(of: .day, in: .month, for: start).map(Array.init) ?? []
        let leading = (calendar.component(.weekday, from: start) - calendar.firstWeekday + 7) % 7
        let filled = Array(repeating: nil, count: leading) + days.map(Optional.some)
        cells = filled + Array(repeating: nil, count: max(0, 42 - filled.count))
        today = offset == 0 ? calendar.component(.day, from: now) : nil
    }
}
