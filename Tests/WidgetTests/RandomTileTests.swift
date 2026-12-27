import AppKit
import BuiltInWidgets
import DockCore
import DockWidgetKit
import RandomInputs
import ScriptedWidgetRuntime
import SwiftUI
import Testing

@testable import ScriptedWidgets

/// Draws tiles with random content, off screen, at every size and edge the dock has.
@MainActor
@Suite("Random tiles")
struct RandomTileTests {
    @Test func anyScriptedTileCanBeDrawn() async throws {
        for seed in RandomInputs.seeds(60) {
            var random = RandomInputs(seed: seed)
            let data = try JSONSerialization.data(withJSONObject: random.tile(), options: .sortedKeys)
            guard let tile = try? ScriptedTile.decode(data) else { continue }
            draw(ScriptedElementsView(elements: tile.elements), &random, seed)
            await Task.yield()
        }
    }

    /// Only widgets that draw from their settings alone: the others would ask this Mac, or the
    /// network, for something.
    @Test(arguments: [
        BuiltInWidgetID.clock, BuiltInWidgetID.timeProgress, BuiltInWidgetID.countdown, BuiltInWidgetID.stickyNote,
    ])
    func anySettingsCanBeDrawn(_ typeID: String) async throws {
        let widget = try #require(BuiltInWidgets.all.first { $0.typeID == typeID })
        let values = ["true", "false", "2026-12-31", "99999-01-01T00:00", "0001-01-01", "Asia/Kathmandu", "blue", "3"]
        for seed in RandomInputs.seeds(20) {
            var random = RandomInputs(seed: seed)
            let settings = widget.settingsSchema.keys.reduce(into: [:]) { settings, key in
                settings[key.name] = random.chance(0.5) ? random.pick(values) : random.text()
            }
            draw(widget.makeView(instance: WidgetInstance(typeID: typeID, settings: settings)), &random, seed)
            await Task.yield()
        }
    }

    private func draw(_ view: some View, _ random: inout RandomInputs, _ seed: Int) {
        let host = NSHostingView(
            rootView:
                view
                .environment(\.dockIconSize, random.pick([24, 48, 96, 192]))
                .environment(\.dockEdge, random.pick(DockSettings.Edge.allCases)))
        let size = host.fittingSize
        #expect(size.width.isFinite && size.height.isFinite, "seed \(seed): \(size)")
        host.frame = CGRect(x: 0, y: 0, width: min(max(size.width, 1), 2_000), height: min(max(size.height, 1), 500))
        host.layoutSubtreeIfNeeded()
        if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: bitmap)
        }
    }
}
