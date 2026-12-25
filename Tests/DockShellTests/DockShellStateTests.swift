import Testing

@testable import DockShell

@MainActor
@Suite("Dock shell state")
struct DockShellStateTests {
    @Test func theDockStaysOpenUntilEveryPopoverCloses() {
        let state = DockShellState()
        #expect(!state.isInteracting)
        state.beginInteraction()
        state.beginInteraction()
        state.endInteraction()
        #expect(state.isInteracting)
        state.endInteraction()
        #expect(!state.isInteracting)
    }

    @Test func anExtraCloseDoesNotCancelTheNextOpen() {
        let state = DockShellState()
        state.endInteraction()
        state.beginInteraction()
        #expect(state.isInteracting)
    }

    @Test func aDragOverTheDockCountsAsDragging() {
        let state = DockShellState()
        #expect(!state.isDragging)
        state.dropIndex = 0
        #expect(state.isDragging)
        state.dropIndex = nil
        #expect(!state.isDragging)
    }

    @Test func aShownDockCanBeSeenUnlessSomethingIsInTheWay() {
        let state = DockShellState()
        #expect(state.canBeSeen)
        state.obstructions.insert(.covered)
        state.obstructions.insert(.displaysAsleep)
        #expect(!state.canBeSeen)
        state.obstructions.remove(.covered)
        #expect(!state.canBeSeen)
        state.obstructions.remove(.displaysAsleep)
        #expect(state.canBeSeen)
        state.isVisible = false
        #expect(!state.canBeSeen)
    }

    @Test func showingTheDockForgetsThatItWasCovered() {
        let state = DockShellState()
        state.obstructions = [.covered, .displaysAsleep]
        state.isVisible = false
        state.isVisible = true
        #expect(state.obstructions == [.displaysAsleep])
    }
}
