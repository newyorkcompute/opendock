import AppKit
import DockCore
import SwiftUI

/// The standard "pill" container for a widget: a rounded, slightly darker
/// surface whose height tracks the dock icon size. Widgets wrap their content in
/// this so every tile in the dock looks like it belongs together.
///
/// On a side edge the dock is a column an icon wide, so the tile is an icon wide instead
/// and as tall as its content needs (at least an icon). Content should stack vertically
/// there (see `WidgetStack`) and let its text shrink to fit (`WidgetPrimaryText` and
/// `WidgetSecondaryText` do).
public struct WidgetTile<Content: View>: View {
    @Environment(\.dockIconSize) private var iconSize
    @Environment(\.dockEdge) private var edge
    @Environment(\.dockIsClearGlass) private var isClearGlass
    @Environment(\.colorScheme) private var colorScheme

    private let minWidth: Double?
    private let fill: AnyShapeStyle?
    private let content: Content

    /// - Parameters:
    ///   - minWidth: The tile's least length along the dock, so it doesn't change size as
    ///     its content does: its width on the bottom edge, its height on a side.
    ///     Work it out from `dockIconSize`, which includes the magnification, so it grows with the tile.
    ///   - fill: What to paint the tile with instead of the standard faint surface, for a
    ///     tile that is a colored object in its own right, such as a sticky note.
    public init(minWidth: Double? = nil, fill: AnyShapeStyle? = nil, @ViewBuilder content: () -> Content) {
        self.minWidth = minWidth
        self.fill = fill
        self.content = content()
    }

    public var body: some View {
        let radius = WidgetMetrics.cornerRadius(for: iconSize)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        sized
            .background(
                shape.fill(fill ?? standardFill)
                    .overlay(shape.strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
            )
            .clipShape(shape)
    }

    /// Faint on a dock that's already light or dark. On clear glass the wallpaper can be any
    /// color, so the tile is tinted away from the text's color instead of toward it. Dark mode
    /// needs more of it: over a white window, a lighter tint ends up as bright as red and blue text.
    private var standardFill: AnyShapeStyle {
        isClearGlass
            ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor).opacity(colorScheme == .dark ? 0.7 : 0.4))
            : AnyShapeStyle(.primary.opacity(0.06))
    }

    @ViewBuilder
    private var sized: some View {
        let minLength = minWidth.map { CGFloat($0) }
        if edge.isVertical {
            content
                .padding(.vertical, WidgetMetrics.verticalPadding(for: iconSize))
                .padding(.horizontal, WidgetMetrics.compactHorizontalPadding(for: iconSize))
                .frame(width: iconSize)
                .frame(minHeight: max(CGFloat(iconSize), minLength ?? 0))
        } else {
            content
                .padding(.horizontal, WidgetMetrics.horizontalPadding(for: iconSize))
                .frame(minWidth: minLength)
                .frame(height: iconSize)
        }
    }
}

/// Lines its content up along the bottom edge and stacks it on a side edge, where the
/// dock is a column an icon wide. Use it for a tile's top-level arrangement.
public struct WidgetStack<Content: View>: View {
    @Environment(\.dockEdge) private var edge

    private let spacing: CGFloat?
    private let content: Content

    public init(spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        let layout =
            edge.isVertical
            ? AnyLayout(VStackLayout(spacing: spacing)) : AnyLayout(HStackLayout(spacing: spacing))
        layout { content }
    }
}

/// Text styles that scale with the dock. Use these instead of fixed fonts so
/// the icon-size slider resizes widgets coherently. The text shrinks, to half its size
/// at most, when a tile is too narrow for it (on a side edge).
public struct WidgetPrimaryText: View {
    @Environment(\.dockIconSize) private var iconSize
    let text: String
    private let minimumScale: Double?
    public init(_ text: String) { self.init(text, minimumScale: nil) }
    /// `minimumScale` replaces the usual floor, for text that must not be cut off.
    init(_ text: String, minimumScale: Double?) {
        self.text = text
        self.minimumScale = minimumScale
    }
    public var body: some View {
        let size = WidgetMetrics.primaryFontSize(for: iconSize)
        Text(text)
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(minimumScale ?? WidgetMetrics.minimumReadableScale(for: size))
    }
}

public struct WidgetSecondaryText: View {
    @Environment(\.dockIconSize) private var iconSize
    let text: String
    public init(_ text: String) { self.text = text }
    public var body: some View {
        Text(text)
            .font(.system(size: WidgetMetrics.secondaryFontSize(for: iconSize), weight: .medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(WidgetMetrics.minimumReadableScale(for: WidgetMetrics.secondaryFontSize(for: iconSize)))
    }
}

/// Picks what a tile an icon wide writes when its text may be too long for it.
public enum WidgetTextFit {
    /// Numbers may be a point smaller than `WidgetMetrics.minimumTextSize` before they're
    /// shortened: "345.67" says more than a slightly larger "346".
    static let minimumNumberSize = WidgetMetrics.minimumTextSize - 1

    /// The first of `options` that fits on a side edge at a readable size, or nil when none
    /// does. `iconSize` is the size at rest, so the text doesn't change as the dock magnifies.
    public static func firstFitting(_ options: [String], iconSize: Double) -> String? {
        let width = iconSize - 2 * WidgetMetrics.compactHorizontalPadding(for: iconSize)
        let font = primaryFont(size: minimumNumberSize)
        // A point to spare: SwiftUI rounds text sizes up.
        return options.first { ($0 as NSString).size(withAttributes: [.font: font]).width <= width - 1 }
    }

    /// The font of `WidgetPrimaryText`, to measure with.
    private static func primaryFont(size: Double) -> NSFont {
        let system = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold)
        return system.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? system
    }
}

/// A number in a tile's primary style, with shorter ways to write it for a side edge, where
/// cutting it off ("$345…") would hide what matters. If even the last one is too long, it
/// shrinks past the usual smallest size.
public struct WidgetNumberText: View {
    @Environment(\.dockIconSize) private var iconSize
    @Environment(\.dockWidgetScale) private var scale
    @Environment(\.dockEdge) private var edge

    private let text: String
    private let shorter: [String]

    public init(_ text: String, shorter: [String] = []) {
        self.text = text
        self.shorter = shorter
    }

    public var body: some View {
        if !edge.isVertical {
            WidgetPrimaryText(text)
        } else if let fitting = WidgetTextFit.firstFitting([text] + shorter, iconSize: iconSize / scale) {
            WidgetPrimaryText(
                fitting, minimumScale: WidgetTextFit.minimumNumberSize / WidgetMetrics.primaryFontSize(for: iconSize))
        } else {
            WidgetPrimaryText(shorter.last ?? text, minimumScale: 0.4)
        }
    }
}

/// A time of day in a tile's primary style. On a side edge too narrow for "10:22 AM", the
/// AM or PM goes on a line of its own.
public struct WidgetTimeText: View {
    @Environment(\.dockIconSize) private var iconSize
    @Environment(\.dockWidgetScale) private var scale
    @Environment(\.dockEdge) private var edge

    private let time: WidgetTimeOfDay

    public init(_ time: WidgetTimeOfDay) { self.time = time }

    public var body: some View {
        if edge.isVertical, let period = time.period,
            WidgetTextFit.firstFitting([time.text], iconSize: iconSize / scale) == nil
        {
            VStack(spacing: 0) {
                WidgetNumberText(time.withoutPeriod)
                WidgetSecondaryText(period)
            }
        } else {
            WidgetNumberText(time.text)
        }
    }
}

/// A time of day as text, whole and in the parts a narrow tile stacks.
public struct WidgetTimeOfDay: Equatable {
    /// "10:22 AM", or "10:22" where the clock has 24 hours.
    public let text: String
    /// "10:22".
    public let withoutPeriod: String
    /// "AM", or nil where the clock has 24 hours.
    public let period: String?

    public init(_ date: Date, seconds: Bool = false, locale: Locale, timeZone: TimeZone) {
        func style(_ amPM: Date.FormatStyle.Symbol.Hour.AMPMStyle) -> Date.FormatStyle {
            let style = Date.FormatStyle(locale: locale, timeZone: timeZone).hour(.defaultDigits(amPM: amPM)).minute()
            return seconds ? style.second() : style
        }
        let whole = date.formatted(style(.abbreviated).attributedStyle)
        text = String(whole.characters)
        withoutPeriod = date.formatted(style(.omitted))
        period = whole.runs.first { $0.dateField == .amPM }.map { String(whole[$0.range].characters) }
    }
}
