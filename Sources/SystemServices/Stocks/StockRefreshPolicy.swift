import Foundation

/// Decides how old prices may get before they're worth fetching again. While a market is
/// closed its prices don't move, so they're checked hourly instead of every few minutes.
enum StockRefreshPolicy {
    /// How often to look while the market is closed. Not never: the source may post a late
    /// closing price, and the next session's date isn't always known.
    static let closedMarketInterval: TimeInterval = 60 * 60
    /// How long after the close prices may still change. Delayed feeds trail by 15 minutes.
    static let settlingTime: TimeInterval = 30 * 60

    /// How old data fetched at `fetchedAt` may get: `maxAge` around the `session`, or longer
    /// when it was fetched with the market closed, though never past the next opening.
    /// Without a session there's no telling, so `maxAge` stands.
    static func maxAge(_ maxAge: TimeInterval, fetchedAt: Date, session: DateInterval?) -> TimeInterval {
        guard let session, session.duration > 0 else { return maxAge }
        let opening: Date
        if fetchedAt < session.start {
            opening = session.start
        } else if fetchedAt >= session.end.addingTimeInterval(settlingTime) {
            // The next session isn't known yet. It starts at the same time of day, on the
            // next day or a later one, so each day's opening time is worth a look.
            let day: TimeInterval = 24 * 60 * 60
            let days = (fetchedAt.timeIntervalSince(session.start) / day).rounded(.down) + 1
            opening = session.start.addingTimeInterval(days * day)
        } else {
            return maxAge
        }
        return max(maxAge, min(closedMarketInterval, opening.timeIntervalSince(fetchedAt)))
    }
}
