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

    /// What the dock's layout records for icon, icon, icon, divider, icon, with the pointer at
    /// `offset` from the row's center.
    private func layOut(edge: DockSettings.Edge, amount: CGFloat, offset: CGFloat) -> DockGeometry {
        var settings = DockSettings()
        settings.edge = edge
        let metrics = DockRowMetrics(settings: settings)
        let geometry = DockGeometry()
        func layOut(pointer: CGFloat?) {
            let layout = DockMagnifyingLayout(
                metrics: metrics, pointer: pointer, selectedID: nil, amount: amount, hoveredID: nil,
                draggedID: nil, gap: DockDropGap(), visibleLength: 2000, geometry: geometry)
            let view = NSHostingView(
                rootView: layout {
                    ForEach(Array(Self.ids.enumerated()), id: \.offset) { index, id in
                        let isDivider = index == Self.dividerIndex
                        Color.clear
                            .frame(
                                width: isDivider && !edge.isVertical ? 1 : metrics.iconSize,
                                height: isDivider && edge.isVertical ? 1 : metrics.iconSize
                            )
                            .dockLayoutRole(.item(id, growth: isDivider ? 0 : 1, hoverable: !isDivider))
                    }
                })
            view.frame.size = view.fittingSize
            view.layoutSubtreeIfNeeded()
        }
        layOut(pointer: nil)
        layOut(pointer: geometry.rowCenter + offset)
        return geometry
    }

    @Test(arguments: [DockSettings.Edge.bottom, .left, .right], [0, 0.5, 1] as [CGFloat])
    func neighborsMeetAtAnyMagnification(edge: DockSettings.Edge, amount: CGFloat) throws {
        for offset in stride(from: CGFloat(-90), through: 90, by: 15) {
            let geometry = layOut(edge: edge, amount: amount, offset: offset)
            let frames = geometry.itemFrames.map { edge.axis.span(of: $0.frame) }
            try #require(frames.count == Self.ids.count)
            func item(at position: CGFloat) -> DockRowItemID? {
                geometry.item(at: edge.isVertical ? CGPoint(x: 0, y: position) : CGPoint(x: position, y: 0))
            }
            // From the first icon to the third, each item's label hands over to the next one's.
            var seen: [DockRowItemID] = []
            for position in stride(from: frames[0].lowerBound, to: frames[2].upperBound, by: 0.25) {
                let id = try #require(item(at: position), "nothing at \(position), pointer \(offset)")
                if seen.last != id { seen.append(id) }
            }
            #expect(seen == Array(Self.ids[0 ... 2]))
            // The divider still has none, and the icon past it does.
            let divider = frames[Self.dividerIndex]
            #expect(item(at: (divider.lowerBound + divider.upperBound) / 2) == nil)
            #expect(item(at: (frames[4].lowerBound + frames[4].upperBound) / 2) == Self.ids[4])
        }
    }
}
