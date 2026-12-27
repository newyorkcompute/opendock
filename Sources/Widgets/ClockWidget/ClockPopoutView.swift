import DockCore
import SwiftUI

/// A month calendar for the clock's time zone with today highlighted.
struct ClockPopoutView: View {
    let instance: WidgetInstance

    @Environment(\.locale) private var locale

    var body: some View {
        let settings = ClockSettings(instance: instance)
        TimelineView(.everyMinute) { context in
            VStack(alignment: .leading, spacing: 10) {
                header(now: context.date, settings: settings)
                MonthGrid(now: context.date, timeZone: settings.timeZone)
            }
        }
        .padding(16)
        .frame(width: 252, alignment: .leading)
    }

    private func header(now: Date, settings: ClockSettings) -> some View {
        let style = Date.FormatStyle(locale: locale, timeZone: settings.timeZone)
        return VStack(alignment: .leading, spacing: 2) {
            Text(now.formatted(style.weekday(.wide).month(.wide).day().year()))
                .font(.headline)
            if settings.usesCustomTimeZone {
                Text(zoneDescription(settings.timeZone, at: now))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// "Oslo · GMT+2 (+6 hr)"
    private func zoneDescription(_ zone: TimeZone, at date: Date) -> String {
        let name =
            zone.identifier.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") }
            ?? zone.identifier
        let offsetSeconds = zone.secondsFromGMT(for: date)
        let hours = Double(offsetSeconds) / 3600
        let gmt = "GMT" + (hours == hours.rounded() ? String(format: "%+.0f", hours) : String(format: "%+.1f", hours))
        let delta = Double(offsetSeconds - TimeZone.current.secondsFromGMT(for: date)) / 3600
        let relative =
            delta == 0
            ? ""
            : " (" + (delta == delta.rounded() ? String(format: "%+.0f", delta) : String(format: "%+.1f", delta))
                + " hr)"
        return "\(name) · \(gmt)\(relative)"
    }
}

/// A compact month grid, with buttons to look at other months. Weekday order follows the
/// user's locale.
private struct MonthGrid: View {
    let now: Date
    let timeZone: TimeZone

    /// Months from the current one. Each opening of the popover starts at the current month.
    @State private var offset = 0

    private var calendar: Calendar {
        var calendar = Calendar.current
        calendar.timeZone = timeZone
        return calendar
    }

    private var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let offset = calendar.firstWeekday - 1
        return Array(symbols[offset...] + symbols[..<offset])
    }

    var body: some View {
        let month = CalendarMonth(offset: offset, from: now, calendar: calendar)
        VStack(spacing: 4) {
            header(month)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
                ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                    Text(symbol).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
                ForEach(Array(month.cells.enumerated()), id: \.offset) { _, day in
                    if let day {
                        let isToday = day == month.today
                        Text("\(day)")
                            .font(.callout)
                            .monospacedDigit()
                            .foregroundStyle(isToday ? Color.white : Color.primary)
                            .frame(width: 28, height: 24)
                            .background {
                                if isToday { Circle().fill(Color.accentColor) }
                            }
                            .accessibilityLabel(isToday ? "Today, \(day)" : "\(day)")
                            .accessibilityAddTraits(isToday ? .isSelected : [])
                    } else {
                        Color.clear.frame(height: 24).accessibilityHidden(true)
                    }
                }
            }
        }
    }

    private func header(_ month: CalendarMonth) -> some View {
        HStack(spacing: 2) {
            Button {
                offset = 0
            } label: {
                Text(month.start.formatted(Date.FormatStyle(timeZone: timeZone).month(.wide).year()))
                    .font(.subheadline.weight(.semibold))
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help("Show the current month")
            .accessibilityHint("Shows the current month")
            Spacer(minLength: 0)
            stepButton("Previous month", symbol: "chevron.backward", by: -1)
            stepButton("Next month", symbol: "chevron.forward", by: 1)
        }
    }

    private func stepButton(_ title: String, symbol: String, by months: Int) -> some View {
        Button {
            offset += months
        } label: {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 20)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }
}
