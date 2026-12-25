import DockCore
import DockWidgetKit
import SwiftUI
import SystemServices

/// The in-dock stocks tile: one symbol's price, change and day line, the symbols in turn,
/// or a short list of changes, per the `style` setting.
struct StocksTileView: View {
    let instance: WidgetInstance

    @Environment(\.dockIconSize) private var iconSize
    @Environment(\.dockEdge) private var edge
    @Environment(\.dockIsVisible) private var isVisible
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var service = StocksService.shared

    /// How long the cycle style shows each symbol.
    static let cyclePeriod: TimeInterval = 6
    /// Rows the list style fits in a tile.
    static let listRows = 3
    /// Symbols the tooltip lists.
    static let tooltipRows = 2 * listRows

    private var settings: StocksSettings { StocksSettings(instance: instance) }

    /// Everything that should restart the refresh loop when it changes.
    private struct RefreshKey: Equatable {
        var symbols: [String]
        var interval: Duration
        var isVisible: Bool
    }

    var body: some View {
        let symbols = settings.symbols
        let refreshed = Self.refreshedSymbols(symbols, style: settings.style)
        labeledTile(symbols)
            // effect: quotes are fetched only while the tile is on screen.
            .task(id: RefreshKey(symbols: refreshed, interval: settings.refreshInterval, isVisible: isVisible)) {
                // Polling stops with the dock hidden; the loop picks up where it left off on reveal.
                guard isVisible, !refreshed.isEmpty else { return }
                await service.autoRefresh(refreshed, every: settings.refreshInterval)
            }
    }

    /// The symbols the tile keeps fresh: the ones it or its tooltip shows. The popover
    /// fetches the rest of a long watchlist when it opens.
    static func refreshedSymbols(_ symbols: [String], style: StocksSettings.Style) -> [String] {
        switch style {
        case .single, .list: Array(symbols.prefix(tooltipRows))
        case .cycle: symbols
        }
    }

    /// The cycle style redraws on its period so the spoken symbol matches the one on screen.
    @ViewBuilder
    private func labeledTile(_ symbols: [String]) -> some View {
        if settings.style == .cycle, symbols.count > 1, isVisible {
            TimelineView(.periodic(from: .now, by: Self.cyclePeriod)) { context in
                tile(symbols, at: context.date)
            }
        } else {
            tile(symbols, at: .now)
        }
    }

    private func tile(_ symbols: [String], at date: Date) -> some View {
        WidgetTile(minWidth: edge.isVertical ? nil : minWidth(for: symbols)) {
            content(symbols, at: date)
        }
        .help(helpText(for: symbols))
        .widgetAccessibility(accessibilityReading(for: symbols, at: date))
    }

    /// Wide enough for a price like "$1,234.56" so the tile doesn't jitter as digits change.
    private func minWidth(for symbols: [String]) -> Double {
        switch settings.style {
        case .single, .cycle:
            return iconSize * (settings.showsChart ? 2.9 : 2.4)
        case .list:
            return iconSize * (symbols.count == 1 ? 2.0 : 2.3)
        }
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ symbols: [String], at date: Date) -> some View {
        if symbols.isEmpty {
            placeholder
        } else {
            switch settings.style {
            case .single:
                quote(for: symbols[0])
            case .cycle:
                let index = symbols.count > 1 ? Self.cycleIndex(at: date, count: symbols.count) : 0
                ZStack {
                    quote(for: symbols[index])
                        .id(index)
                        .transition(reduceMotion ? .identity : .opacity)
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: index)
            case .list:
                list(symbols)
            }
        }
    }

    /// Which symbol the cycle style shows at `date`.
    static func cycleIndex(at date: Date, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return Int(date.timeIntervalSinceReferenceDate / cyclePeriod) % count
    }

    private var placeholder: some View {
        WidgetStack(spacing: iconSize * (edge.isVertical ? 0.06 : 0.14)) {
            Image(systemName: StocksWidget.systemImage)
                .font(.system(size: iconSize * 0.4, weight: .medium))
                .foregroundStyle(.secondary)
            WidgetSecondaryText("No symbols")
        }
    }

    // MARK: One symbol

    @ViewBuilder
    private func quote(for symbol: String) -> some View {
        let feed = service.feed(for: symbol)
        let chart = settings.showsChart ? feed.chart(for: .oneDay) : nil
        if edge.isVertical {
            VStack(spacing: 0) {
                WidgetSecondaryText(symbol)
                WidgetNumberText(priceText(for: feed), shorter: shorterPrices(for: feed))
                changeLabel(for: feed, size: WidgetMetrics.secondaryFontSize(for: iconSize))
                if settings.showsChart {
                    StockChartView(chart: chart, session: feed.quote?.regularSession)
                        .frame(width: iconSize * 0.8, height: iconSize * 0.36)
                        .padding(.top, iconSize * 0.04)
                }
            }
        } else {
            HStack(spacing: iconSize * 0.16) {
                VStack(alignment: .leading, spacing: 0) {
                    WidgetSecondaryText(symbol)
                    WidgetPrimaryText(priceText(for: feed))
                }
                if settings.showsChart {
                    VStack(alignment: .trailing, spacing: iconSize * 0.02) {
                        StockChartView(chart: chart, session: feed.quote?.regularSession)
                            .frame(width: iconSize * 1.1, height: iconSize * 0.4)
                        changeLabel(for: feed, size: WidgetMetrics.secondaryFontSize(for: iconSize))
                    }
                } else {
                    changeLabel(for: feed, size: WidgetMetrics.secondaryFontSize(for: iconSize) * 1.2)
                }
            }
        }
    }

    private func changeLabel(for feed: StockFeed, size: Double) -> some View {
        Text(changeText(for: feed))
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(changeColor(for: feed))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
    }

    // MARK: List

    private func list(_ symbols: [String]) -> some View {
        let shown = Array(symbols.prefix(Self.listRows))
        let size = rowFontSize(rows: shown.count)
        return VStack(alignment: edge.isVertical ? .center : .leading, spacing: iconSize * 0.02) {
            ForEach(shown, id: \.self) { symbol in
                let feed = service.feed(for: symbol)
                if edge.isVertical {
                    VStack(spacing: 0) {
                        Text(symbol)
                            .font(.system(size: size * 0.85, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                        changeLabel(for: feed, size: size)
                    }
                } else {
                    HStack(spacing: iconSize * 0.12) {
                        Text(symbol)
                            .font(.system(size: size, weight: .semibold, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                        Spacer(minLength: 0)
                        changeLabel(for: feed, size: size)
                    }
                }
            }
        }
    }

    /// Text that fits `rows` rows in a tile an icon tall.
    private func rowFontSize(rows: Int) -> Double {
        let factor: Double =
            switch rows {
            case 1: 0.3
            case 2: 0.25
            default: 0.2
            }
        return max(9, iconSize * factor)
    }

    // MARK: Text

    private func priceText(for feed: StockFeed) -> String {
        guard let quote = feed.quote else { return "—" }
        return StockFormatting.price(quote.price, currency: quote.currency, fractionDigits: quote.fractionDigits)
    }

    /// What a side edge writes when the price is too long for it: without the currency, then
    /// without the cents. The tooltip and the popover have the whole price.
    private func shorterPrices(for feed: StockFeed) -> [String] {
        guard let quote = feed.quote else { return [] }
        return StockFormatting.shorterPrices(quote.price, fractionDigits: quote.fractionDigits)
    }

    /// The day's move, or what's wrong when there's nothing (fresh) to show.
    private func changeText(for feed: StockFeed) -> String {
        guard let quote = feed.quote else {
            return feed.error?.shortDescription ?? "Loading…"
        }
        if let error = feed.error, feed.isStale(maxAge: settings.refreshInterval, at: Date()) {
            return error.shortDescription
        }
        return settings.changeText(for: quote)
    }

    private func changeColor(for feed: StockFeed) -> Color {
        guard let quote = feed.quote, feed.error == nil || !feed.isStale(maxAge: settings.refreshInterval, at: Date())
        else { return .secondary }
        return StockStyle.color(for: quote.move)
    }

    private func summary(for symbol: String) -> String {
        let feed = service.feed(for: symbol)
        guard let quote = feed.quote else {
            return "\(symbol): \(feed.error?.shortDescription ?? "loading")"
        }
        let change = StockFormatting.changeWithPercent(
            quote.change, fraction: quote.changeFraction, fractionDigits: quote.fractionDigits)
        return "\(symbol) \(priceText(for: feed)) \(change)"
    }

    private func helpText(for symbols: [String]) -> String {
        guard !symbols.isEmpty else { return "Stocks: add symbols in Settings" }
        var lines = symbols.prefix(Self.tooltipRows).map(summary(for:))
        if let fetchedAt = service.feed(for: symbols[0]).quote?.fetchedAt {
            lines.append("Updated \(fetchedAt.formatted(date: .omitted, time: .shortened))")
        }
        return lines.joined(separator: "\n")
    }

    private func accessibilityReading(for symbols: [String], at date: Date) -> WidgetAccessibilityReading {
        guard !symbols.isEmpty else { return WidgetAccessibility.reading("Stocks", value: ["No symbols"]) }
        let shown: [String] =
            switch settings.style {
            case .single: [symbols[0]]
            case .cycle: [symbols[Self.cycleIndex(at: date, count: symbols.count)]]
            case .list: Array(symbols.prefix(Self.listRows))
            }
        return WidgetAccessibility.reading("Stocks", value: shown.map(summary(for:)))
    }
}
