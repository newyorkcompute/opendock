import AppKit
import BuiltInWidgets
import DockCore
import DockWidgetKit
import SwiftUI
import Testing

/// The dock makes room for a magnified tile in proportion to its size at rest, so a tile that
/// grows more than that covers its neighbors.
@MainActor
@Suite("Magnified tiles")
struct MagnifiedTileTests {
    /// Widgets that ask this Mac and the network for nothing while the dock is hidden, as it is
    /// here, with settings that change how their tiles are laid out.
    private nonisolated static let instances: [WidgetInstance] =
        [
            (BuiltInWidgetID.stocks, [:]),
            (BuiltInWidgetID.stocks, ["showChart": "false"]),
            (BuiltInWidgetID.stocks, ["style": "list"]),
            (BuiltInWidgetID.stocks, ["style": "list", "symbols": "AAPL"]),
            (BuiltInWidgetID.network, [:]),
            (BuiltInWidgetID.network, ["showHistory": "false"]),
            (BuiltInWidgetID.network, ["showUpload": "false"]),
            (BuiltInWidgetID.systemActivity, [:]),
            (BuiltInWidgetID.weather, [:]),
            (BuiltInWidgetID.clock, [:]),
            (BuiltInWidgetID.timeProgress, [:]),
            (BuiltInWidgetID.focusTimer, [:]),
            (BuiltInWidgetID.countdown, [:]),
            (BuiltInWidgetID.stopwatch, [:]),
            (BuiltInWidgetID.alarm, [:]),
            (BuiltInWidgetID.stickyNote, ["text": "Water the plants"]),
        ].map { WidgetInstance(typeID: $0.0, settings: $0.1) }

    @Test(arguments: instances, DockSettings.Edge.allCases)
    func tilesStayInTheRoomTheDockMakes(instance: WidgetInstance, edge: DockSettings.Edge) throws {
        let widget = try #require(BuiltInWidgets.all.first { $0.typeID == instance.typeID })
        let tile = widget.makeView(instance: instance)
        for iconSize in [32, 48, 96] as [Double] {
            let resting = length(of: tile, iconSize: iconSize, scale: 1, edge: edge)
            // A widget's peak at the smallest, default, and largest magnification.
            for scale in [1.12, 1.3, 1.6] {
                let magnified = length(of: tile, iconSize: iconSize, scale: scale, edge: edge)
                // Text is measured in whole points, so a tile can be a little off. The gap
                // between items is 6 points or more.
                #expect(
                    magnified <= resting * scale + 3,
                    "\(resting) points at rest and \(magnified) at \(scale)x, with \(iconSize)-point icons")
            }
        }
    }

    /// The tile's natural length along the dock, laid out as the dock does at `scale`.
    private func length(of tile: some View, iconSize: Double, scale: Double, edge: DockSettings.Edge) -> Double {
        let host = NSHostingView(
            rootView:
                tile
                .fixedSize()
                .environment(\.dockIconSize, iconSize * scale)
                .environment(\.dockWidgetScale, scale)
                .environment(\.dockEdge, edge)
                .environment(\.dockIsVisible, false)
                .environment(\.widgetsMayRequestAccess, false))
        return edge.axis.length(of: host.fittingSize)
    }
}
