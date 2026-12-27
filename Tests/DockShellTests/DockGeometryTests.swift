import AppKit
import DockCore
import DockWidgetKit
import SwiftUI
import Testing

@testable import DockShell

@MainActor
@Suite("Dock hit testing")
struct DockGeometryTests {
    private static let ids = (0 ..< 5).map { _ in DockRowItemID.pinned(UUID()) }
    private static let dividerIndex = 3

    /// The dock's layout with icon, icon, icon, divider, icon, magnified by `amount`.
    private func row(
        edge: DockSettings.Edge, amount: CGFloat, pointer: CGFloat?, geometry: DockGeometry
    ) -> some View {
        var settings = DockSettings()
        settings.edge = edge
        let metrics = DockRowMetrics(settings: settings)
        let layout = DockMagnifyingLayout(
            metrics: metrics, pointer: pointer, selectedID: nil, amount: amount, hoveredID: nil,
            draggedID: nil, gap: DockDropGap(), visibleLength: 2000, geometry: geometry)
        return layout {
            ForEach(Array(Self.ids.enumerated()), id: \.offset) { index, id in
                let isDivider = index == Self.dividerIndex
                Color.clear
                    .frame(
                        width: isDivider && !edge.isVertical ? 1 : metrics.iconSize,
                        height: isDivider && edge.isVertical ? 1 : metrics.iconSize
                    )
                    .dockLayoutRole(.item(id, growth: isDivider ? 0 : 1, hoverable: !isDivider))
            }
        }
    }

    @Test(arguments: [DockSettings.Edge.bottom, .left, .right], [0, 0.5, 1] as [CGFloat])
    func neighborsMeetAtAnyMagnification(edge: DockSettings.Edge, amount: CGFloat) throws {
        let geometry = DockGeometry()
        let view = NSHostingView(rootView: row(edge: edge, amount: amount, pointer: nil, geometry: geometry))
        view.frame.size = view.fittingSize
        view.layoutSubtreeIfNeeded()
        let center = geometry.rowCenter
        func item(at position: CGFloat) -> DockRowItemID? {
            geometry.item(at: edge.isVertical ? CGPoint(x: 0, y: position) : CGPoint(x: position, y: 0))
        }

        // The pointer over the first icon, the second, between the second and third, and past them.
        for offset in [-80, -30, 0, 60] as [CGFloat] {
            view.rootView = row(edge: edge, amount: amount, pointer: center + offset, geometry: geometry)
            view.layoutSubtreeIfNeeded()
            let frames = geometry.itemFrames.map { edge.axis.span(of: $0.frame) }
            try #require(frames.count == Self.ids.count)

            // From the first icon to the third, each item's label hands over to the next one's.
            // Magnified gaps are a few points wide, so a quarter point can't step over one.
            var seen: [DockRowItemID?] = []
            for position in stride(from: frames[0].lowerBound, to: frames[2].upperBound, by: 0.25) {
                let id = item(at: position)
                if seen.isEmpty || seen[seen.count - 1] != id { seen.append(id) }
            }
            #expect(seen == Array(Self.ids[0 ... 2]), "pointer \(offset) from the center")
            // The divider still has none, and the icon past it does.
            let divider = frames[Self.dividerIndex]
            #expect(item(at: (divider.lowerBound + divider.upperBound) / 2) == nil)
            #expect(item(at: (frames[4].lowerBound + frames[4].upperBound) / 2) == Self.ids[4])
        }
    }

    /// The room for the running indicator must not push the icons off the middle of the dock.
    @Test(arguments: [DockSettings.Edge.bottom, .left, .right], [32, 48, 96] as [Double])
    func iconsAreCenteredAcrossTheDock(edge: DockSettings.Edge, iconSize: Double) throws {
        var settings = DockSettings()
        settings.edge = edge
        settings.iconSize = iconSize
        let metrics = DockRowMetrics(settings: settings)
        let geometry = DockGeometry()
        let layout = DockMagnifyingLayout(
            metrics: metrics, pointer: nil, selectedID: nil, amount: 0, hoveredID: nil,
            draggedID: nil, gap: DockDropGap(), visibleLength: 2000, geometry: geometry)
        let row = layout {
            DockBaselineStack {
                Color.clear.frame(width: iconSize, height: iconSize)
            } indicator: {
                Color.clear.frame(width: 4, height: 4)
            }
            .dockLayoutRole(.item(Self.ids[0], growth: 1, hoverable: true))
            DockDivider()
                .dockLayoutRole(.item(Self.ids[1], growth: 0, hoverable: false))
        }
        .environment(\.dockEdge, edge)
        .environment(\.dockIconSize, iconSize)
        let view = NSHostingView(rootView: row)
        view.frame.size = view.fittingSize
        view.layoutSubtreeIfNeeded()

        let space = DockEdgeSpace(edge: edge, bounds: CGRect(origin: .zero, size: view.frame.size))
        try #require(geometry.itemFrames.count == 2)
        for item in geometry.itemFrames {
            // An item is its icon and, on the side toward the screen edge, the indicator's room.
            let near = space.nearDepth(of: item.frame) + DockRowMetrics.indicatorRoom - metrics.edgeInset
            // At rest, the hit zone ends at the surface's far side.
            let far = space.farDepth(of: geometry.hitZone) - space.farDepth(of: item.frame)
            #expect(near == far)
            #expect(edge.axis.thickness(of: item.frame.size) == metrics.iconSize + DockRowMetrics.indicatorRoom)
        }
    }
}
