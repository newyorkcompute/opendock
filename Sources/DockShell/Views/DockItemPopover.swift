import DockCore
import SwiftUI

extension View {
    /// The popover of a dock item (a folder's contents, a widget's popout). The dock doesn't
    /// hide while it's open, and `open` is called when the keyboard asks for it.
    func dockItemPopover(
        isPresented: Binding<Bool>, item: DockItem.ID, open: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> some View
    ) -> some View {
        modifier(DockItemPopover(isPresented: isPresented, item: item, open: open, popover: content))
    }
}

private struct DockItemPopover<Popover: View>: ViewModifier {
    @Binding var isPresented: Bool
    let item: DockItem.ID
    let open: () -> Void
    @ViewBuilder let popover: () -> Popover

    @Environment(DockShellState.self) private var shellState
    @Environment(\.dockEdge) private var edge

    func body(content: Content) -> some View {
        content
            .popover(isPresented: $isPresented, arrowEdge: edge.popoverArrowEdge, content: popover)
            // effect: SwiftUI closes popovers itself, the keyboard's request and clicks outside
            // come from the controller, and the item can go away with its popover still open.
            .onChange(of: shellState.popoverDismissals) { isPresented = false }
            .onChange(of: isPresented) { _, shown in
                if shown { shellState.beginInteraction() } else { shellState.endInteraction() }
            }
            .onChange(of: shellState.popoverRequest) { _, request in
                // Space, while the keyboard controls the dock.
                if request?.item == item { open() }
            }
            .onDisappear {
                // Switching profiles can take the item away with its popover still open.
                if isPresented { shellState.endInteraction() }
            }
    }
}
