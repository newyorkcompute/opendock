import AppKit
import DockCore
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
}
