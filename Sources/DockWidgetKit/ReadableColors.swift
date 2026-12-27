import AppKit
import SwiftUI

/// The system colors, darkened in light mode so that text and thin rings in them can be read on
/// a tile or in a popover. The system's own green, yellow, orange, and teal are too pale for that
/// on a light background; in dark mode these are the system colors.
nonisolated public extension Color {
    static let readableGreen = Color(lightHex: ReadableHex.green, dark: .systemGreen)
    static let readableYellow = Color(lightHex: ReadableHex.yellow, dark: .systemYellow)
    static let readableOrange = Color(lightHex: ReadableHex.orange, dark: .systemOrange)
    static let readableRed = Color(lightHex: ReadableHex.red, dark: .systemRed)
    static let readableTeal = Color(lightHex: ReadableHex.teal, dark: .systemTeal)
    static let readableBlue = Color(lightHex: ReadableHex.blue, dark: .systemBlue)

    /// Behind white text, in light and dark mode alike.
    static let greenBehindWhiteText = Color(nsColor: NSColor(hex: ReadableHex.green))
    static let redBehindWhiteText = Color(nsColor: NSColor(hex: ReadableHex.red))
}

nonisolated private extension Color {
    /// `lightHex` is `0xRRGGBB`, for light mode.
    init(lightHex: UInt32, dark: NSColor) {
        let light = NSColor(hex: lightHex)
        // SwiftUI can resolve colors off the main thread, so this mustn't be main-actor isolated.
        self.init(
            nsColor: NSColor(name: nil) { @Sendable appearance in
                appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            })
    }
}

/// The light mode colors. `ReadableColorsTests` checks their contrast.
nonisolated private enum ReadableHex {
    static let green: UInt32 = 0x00702D
    static let yellow: UInt32 = 0x8A6500
    static let orange: UInt32 = 0x984800
    static let red: UInt32 = 0xC00012
    static let teal: UInt32 = 0x006672
    static let blue: UInt32 = 0x0056BE
}

nonisolated private extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255, alpha: 1)
    }
}
