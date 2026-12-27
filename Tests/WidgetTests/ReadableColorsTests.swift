import AppKit
import DockWidgetKit
import SwiftUI
import Testing

@testable import WeatherWidget

@MainActor
@Suite("Readable colors")
struct ReadableColorsTests {
    /// The tile's surface on white and on the light window gray: both with 6% black over them.
    private static let lightTiles = [0.94, 0.87]

    nonisolated private static let textColors: [Color] = [
        .readableGreen, .readableOrange, .readableRed, .readableTeal, .readableBlue,
    ]
    nonisolated private static let graphicColors: [Color] = [
        .readableYellow, WeatherSymbolPalette.cloud, WeatherSymbolPalette.sun, WeatherSymbolPalette.moon,
    ]

    @Test(arguments: textColors) func textCanBeReadOnALightTile(color: Color) throws {
        for white in Self.lightTiles {
            #expect(try contrast(color, .aqua, onGray: white) >= 4.5)
        }
    }

    @Test(arguments: graphicColors) func graphicsStandOutOnALightTile(color: Color) throws {
        for white in Self.lightTiles {
            #expect(try contrast(color, .aqua, onGray: white) >= 3)
        }
    }

    @Test(arguments: [Color.greenBehindWhiteText, .redBehindWhiteText], [NSAppearance.Name.aqua, .darkAqua])
    func whiteTextCanBeReadOnAPill(color: Color, appearance: NSAppearance.Name) throws {
        #expect(try contrast(color, appearance, onGray: 1) >= 4.5)
    }

    @Test func darkModeKeepsTheSystemColor() throws {
        for name in [NSAppearance.Name.darkAqua, .vibrantDark] {
            #expect(try components(.readableGreen, name) == components(Color(nsColor: .systemGreen), name))
        }
    }

    @Test func weatherSymbolsColorTheirLayersInOrder() {
        let cloudy = WeatherSymbolPalette.layers(of: "cloud.sun.rain.fill")
        #expect(cloudy.first == WeatherSymbolPalette.cloud)
        #expect(cloudy.second == WeatherSymbolPalette.sun)
        #expect(cloudy.third == WeatherSymbolPalette.rain)
        #expect(WeatherSymbolPalette.layers(of: "cloud.bolt.rain.fill").second == WeatherSymbolPalette.rain)
        #expect(WeatherSymbolPalette.layers(of: "sun.max.fill").first == WeatherSymbolPalette.sun)
        #expect(WeatherSymbolPalette.layers(of: "snowflake").first == WeatherSymbolPalette.rain)
    }

    // MARK: Contrast, as WCAG defines it

    private func components(_ color: Color, _ appearance: NSAppearance.Name) throws -> [CGFloat] {
        var resolved: NSColor?
        try #require(NSAppearance(named: appearance)).performAsCurrentDrawingAppearance {
            resolved = NSColor(color).usingColorSpace(.sRGB)
        }
        let color = try #require(resolved)
        return [color.redComponent, color.greenComponent, color.blueComponent]
    }

    private func contrast(_ color: Color, _ appearance: NSAppearance.Name, onGray white: Double) throws -> Double {
        let parts = try components(color, appearance).map { linear(Double($0)) }
        let luminance = 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2]
        let (light, dark) = (max(luminance, linear(white)), min(luminance, linear(white)))
        return (light + 0.05) / (dark + 0.05)
    }

    private func linear(_ value: Double) -> Double {
        value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
}
