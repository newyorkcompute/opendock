import Testing

@testable import DockCore

@Suite("Fitting the dock to its display")
struct DockFitTests {
    /// Lays out and refits until the size settles, as the shell does. `length` gives the
    /// row's length at an icon size.
    private func settle(
        from start: Double, preferred: Double, available: Double, length: (Double) -> Double
    ) -> Double? {
        var size = start
        for _ in 0 ..< 10 {
            let next = DockFit.iconSize(
                current: size, preferred: preferred, length: length(size), available: available)
            if next == size { return size }
            size = next
        }
        return nil
    }

    @Test func aRowThatFitsKeepsTheChosenSize() {
        #expect(DockFit.iconSize(current: 48, preferred: 48, length: 900, available: 1450) == 48)
        #expect(DockFit.iconSize(current: 48, preferred: 48, length: 1450, available: 1450) == 48)
    }

    @Test func aRowThatIsTooLongShrinksUntilItFits() throws {
        // Part of the length doesn't scale with the icons.
        let length = { (size: Double) in 120 + size * 30 }
        let size = try #require(settle(from: 64, preferred: 64, available: 1450, length: length))
        #expect(size < 64)
        #expect(length(size) <= 1450)
        #expect(length(size + 3) > 1450)
    }

    @Test func itGrowsBackWhenThereIsRoomAgain() {
        #expect(settle(from: 40, preferred: 56, available: 1450) { $0 * 20 } == 56)
        #expect(settle(from: 55, preferred: 56, available: 1450) { $0 * 20 } == 56)
    }

    @Test func aSmallerChoiceAppliesAtOnce() {
        #expect(DockFit.iconSize(current: 48, preferred: 32, length: 900, available: 1450) == 32)
    }

    @Test func iconsStopShrinkingAtTheMinimum() {
        #expect(settle(from: 48, preferred: 48, available: 400) { $0 * 60 } == DockFit.minimumIconSize)
    }

    @Test(arguments: Array(stride(from: 600.0, through: 2000, by: 50)))
    func itAlwaysSettles(available: Double) {
        #expect(settle(from: 96, preferred: 96, available: available) { max(300, $0 * 9) + $0 * 14 } != nil)
        #expect(settle(from: 24, preferred: 96, available: available) { max(300, $0 * 9) + $0 * 14 } != nil)
    }

    @Test(arguments: [1.0, 1.5, 2.0])
    func aFittedRowStaysOnTheDisplayWhereverItIsMagnified(peakScale: Double) throws {
        let available = 1332.0
        // Icons around a few wide widgets, whose text stops shrinking.
        func slots(_ size: Double) -> [DockMagnification.Slot] {
            let icon = DockMagnification.Slot(width: size * 1.14, growth: 1)
            let widget = DockMagnification.Slot(
                width: max(120, size * 3), growth: DockMagnification.widgetGrowth)
            return Array(repeating: icon, count: 8) + Array(repeating: widget, count: 4)
                + Array(repeating: icon, count: 3)
        }
        func radius(_ size: Double) -> Double { DockMagnification.dockRadiusInSlots * size * 1.14 }

        let size = try #require(
            settle(from: 80, preferred: 80, available: available) {
                DockFit.rowLength(slots($0), peakScale: peakScale, radius: radius($0))
            })
        #expect(size > DockFit.minimumIconSize)

        let resting = slots(size).reduce(0) { $0 + $1.width }
        let margin = (available - resting) / 2
        for pointer in stride(from: -radius(size), through: resting + radius(size), by: 3) {
            let row = DockMagnification.row(
                slots(size), pointer: pointer, peakScale: peakScale, radius: radius(size))
            #expect(row.leadingEdge >= -margin)
            #expect(row.trailingEdge <= resting + margin)
        }
    }
}
