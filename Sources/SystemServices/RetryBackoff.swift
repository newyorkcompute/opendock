import Foundation

/// How long a feed waits before asking again after its source answered with an error: a
/// minute at first, then twice as long after each failure in a row, up to half an hour. A
/// mistyped ticker or a source that's down is then asked a few times an hour, not sixty.
enum RetryBackoff {
    static let initial: Duration = .seconds(60)
    static let maximum: Duration = .seconds(30 * 60)

    /// The wait after `failures` failures in a row. Zero (no failure, or one that never
    /// reached the source, such as being offline) waits the initial interval.
    static func delay(afterFailures failures: Int) -> Duration {
        // Past this many doublings the maximum applies anyway.
        let doublings = min(max(failures - 1, 0), 10)
        return min(maximum, initial * (1 << doublings))
    }
}
