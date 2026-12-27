import Foundation

/// How a clock counts the hours. The raw values are stored in users' layouts.
public enum ClockHourFormat: String, CaseIterable, Sendable {
    /// As the Mac's region and its 24-hour setting say.
    case automatic
    case twelve
    case twentyFour

    /// `locale` with this hour format, for formatting a time.
    public func locale(from locale: Locale) -> Locale {
        let cycle: Locale.HourCycle
        switch self {
        case .automatic: return locale
        case .twelve: cycle = .oneToTwelve
        case .twentyFour: cycle = .zeroToTwentyThree
        }
        var components = Locale.Components(locale: locale)
        components.hourCycle = cycle
        return Locale(components: components)
    }
}
