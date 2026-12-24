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
}
