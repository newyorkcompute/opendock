import DockCore
import DockWidgetKit
import SwiftUI
import SystemServices

/// Dispatches a `DockItem` to the right view and makes it draggable for reordering
/// (drops are handled by `DockHostingView`). Magnification is done by
/// `DockMagnifyingLayout`, which proposes a larger size; item views fill it.
struct DockItemView: View {
    let item: DockItem
    let controller: DockController

    @Environment(DockShellState.self) private var shellState
    @Environment(\.dockIconSize) private var iconSize
    @Environment(\.dockEdge) private var edge

    var body: some View {
        content
            .opacity(shellState.draggingRowID == .pinned(item.id) ? 0 : 1)
            .draggable(item.id.uuidString) {
                dragPreview
            }
    }

    @ViewBuilder
    private var content: some View {
        switch item.kind {
        case let .app(app):
            AppItemView(app: app, rowID: .pinned(item.id), controller: controller)
        case let .folder(folder):
            FolderItemView(item: item, folder: folder, controller: controller)
        case let .spacer(spacer):
            SpacerItemView(item: item, spacer: spacer, controller: controller)
        case let .widget(instance):
            WidgetItemView(item: item, instance: instance, controller: controller)
        case .divider:
            DividerItemView(item: item, controller: controller)
        case .trash:
            // Never reached: the Trash isn't among `store.items`, and `TrashItemView` draws it
            // at the end of the row.
            EmptyView()
        }
    }

    @ViewBuilder
    private var dragPreview: some View {
        switch item.kind {
        case let .app(app):
            Image(nsImage: AppIconProvider.shared.icon(for: app.url))
                .resizable()
                .frame(width: iconSize, height: iconSize)
        case let .folder(folder):
            Image(nsImage: AppIconProvider.shared.icon(for: folder.url))
                .resizable()
                .frame(width: iconSize, height: iconSize)
        case .divider:
            let size = edge.axis.size(length: 2, thickness: iconSize * 0.8)
            Capsule()
                .fill(.secondary)
                .frame(width: size.width, height: size.height)
        default:
            RoundedRectangle(cornerRadius: 10)
                .fill(.secondary.opacity(0.3))
                .frame(width: iconSize, height: iconSize)
        }
    }
}

extension Image {
    /// A square icon that is `restingSize` when nothing is magnified and fills
    /// whatever larger square the layout proposes when it is.
    func dockIcon(restingSize: Double) -> some View {
        resizable()
            .interpolation(.high)
            .aspectRatio(1, contentMode: .fit)
            .frame(idealWidth: restingSize, idealHeight: restingSize)
    }
}

/// An icon with its running indicator (or the room for one) on the screen-edge side of it:
/// under it on the bottom edge, beside it on a side, as in Apple's Dock.
struct DockBaselineStack<Icon: View, Indicator: View>: View {
    @Environment(\.dockEdge) private var edge

    private let icon: Icon
    private let indicator: Indicator

    init(@ViewBuilder icon: () -> Icon, @ViewBuilder indicator: () -> Indicator) {
        self.icon = icon()
        self.indicator = indicator()
    }

    var body: some View {
        switch edge {
        case .bottom:
            VStack(spacing: 2) {
                icon
                indicator
            }
        case .left:
            HStack(spacing: 2) {
                indicator
                icon
            }
        case .right:
            HStack(spacing: 2) {
                icon
                indicator
            }
        }
    }
}

// MARK: - App

/// A running or recent app in the sections after the pinned items. Draggable like a pinned
/// item (the controller tells the drags apart by their row ID, see `DockRowDrag`): into the
/// pinned items to pin it there, and a recent app off the dock or onto the Trash to forget it.
struct SectionAppItemView: View {
    let app: AppItem
    let rowID: DockRowItemID
    let controller: DockController

    @Environment(DockShellState.self) private var shellState
    @Environment(\.dockIconSize) private var iconSize

    var body: some View {
        AppItemView(app: app, rowID: rowID, controller: controller)
            .opacity(shellState.draggingRowID == rowID ? 0 : 1)
            // What the drag carries is never read: the drop knows the item from where the
            // drag began (see `DockController.beginReorder`), as for pinned items.
            .draggable(app.url.lastPathComponent) {
                Image(nsImage: AppIconProvider.shared.icon(for: app.url))
                    .resizable()
                    .frame(width: iconSize, height: iconSize)
            }
    }
}

struct AppItemView: View {
    let app: AppItem
    /// Which row item this is: a pinned app, a running app, or a recent app.
    let rowID: DockRowItemID
    let controller: DockController

    @Environment(DockStore.self) private var store
    @Environment(RunningAppsMonitor.self) private var running
    @Environment(DockBadgeMonitor.self) private var badges
    @Environment(DockShellState.self) private var shellState
    @Environment(\.dockIconSize) private var iconSize

    private var isRunning: Bool { running.isRunning(bundleIdentifier: app.bundleIdentifier, bundleURL: app.url) }
    private var exists: Bool { FileManager.default.fileExists(atPath: app.url.path) }

    var body: some View {
        let badge = badges.label(for: app)
        DockBaselineStack {
            Image(nsImage: AppIconProvider.shared.icon(for: app.url))
                .dockIcon(restingSize: iconSize)
                .opacity(exists ? 1 : 0.4)
                .overlay(alignment: .bottomTrailing) {
                    if !exists {
                        Image(systemName: "questionmark.circle.fill")
                            .foregroundStyle(.white, .red)
                            .font(.system(size: iconSize * 0.3))
                    }
                }
                .dockPressFeedback(rowID)
                .dockBadge(badge)
                .launchBounce(shellState.launchBounces.bounce(for: app))
        } indicator: {
            runningIndicator
        }
        .contentShape(Rectangle())
        .onTapGesture {
            controller.appClicked(app)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(app.displayName)
        .accessibilityValue(DockItemAccessibility.appValue(exists: exists, isRunning: isRunning, badge: badge))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default) { controller.appClicked(app) }
        // Right-clicks open the menu through the controller (see `installContextClickMonitor`).
        .accessibilityAction(.showMenu) {
            controller.showAppMenu(for: app, id: rowID)
        }
    }

    @ViewBuilder
    private var runningIndicator: some View {
        Circle()
            .fill(.primary.opacity(0.75))
            .frame(width: 4, height: 4)
            .opacity(store.settings.showRunningIndicators && isRunning ? 1 : 0)
    }
}

// MARK: - Folder

/// Clicking opens the folder in Finder. Clicking and holding, or Browse in its menu, shows
/// its contents in a popover instead.
struct FolderItemView: View {
    let item: DockItem
    let folder: FolderItem
    let controller: DockController

    @Environment(DockStore.self) private var store
    @Environment(\.dockIconSize) private var iconSize

    @State private var showingContents = false
    /// The icon's hop when items land in the folder.
    @State private var arrivalHop: LaunchBounce?

    private static let holdDuration = 0.4
    private static let arrivalCheckInterval = Duration.seconds(2)

    var body: some View {
        DockBaselineStack {
            Image(nsImage: AppIconProvider.shared.icon(for: folder.url))
                .dockIcon(restingSize: iconSize)
                .dockPressFeedback(.pinned(item.id))
                .launchBounce(arrivalHop)
        } indicator: {
            Color.clear.frame(width: 4, height: 4) // keep baseline aligned with apps
        }
        .contentShape(Rectangle())
        // effect: files land in the folder from outside the app, and only the drawn icon hops.
        .task(id: folder.url) { await hopOnArrivals() }
        .gesture(
            // Exclusive, so letting go after the hold doesn't count as a click as well.
            LongPressGesture(minimumDuration: Self.holdDuration)
                .exclusively(before: TapGesture())
                .onEnded { gesture in
                    switch gesture {
                    case .first: browse()
                    case .second: AppLauncher.open(folder)
                    }
                }
        )
        .dockItemPopover(isPresented: $showingContents, item: item.id, open: browse) {
            FolderBrowserView(folder: folder, sortOrderChanged: setSortOrder) { showingContents = false }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(folder.displayName)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens in Finder")
        .accessibilityAction(.default) { AppLauncher.open(folder) }
        .accessibilityAction(named: "Browse") { browse() }
        .contextMenu {
            Text(folder.displayName)
            Divider()
            if FolderListing.isBrowsable(folder.url) {
                Button("Browse") { showingContents = true }
            }
            Button("Open") { AppLauncher.open(folder) }
            Button("Show in Finder") { AppLauncher.revealInFinder(folder.url) }
            Divider()
            Button("Remove from Dock", role: .destructive) { store.remove(id: item.id) }
        }
    }

    /// Files pinned to the dock have no contents to show, so they just open.
    private func browse() {
        if FolderListing.isBrowsable(folder.url) {
            showingContents = true
        } else {
            AppLauncher.open(folder)
        }
    }

    private func setSortOrder(_ order: FolderSortOrder) {
        var updated = folder
        updated.sortOrder = order
        var copy = item
        copy.kind = .folder(updated)
        store.updateItem(copy)
    }

    // MARK: Arrivals

    /// Hops the icon once when something lands in the folder, as Apple's Dock bounces
    /// Downloads, until the task is cancelled.
    ///
    /// It checks how many entries the folder has every couple of seconds. A `FolderWatcher`
    /// would notice sooner, but it has to open the folder, and for Downloads, Desktop, or
    /// Documents macOS then asks the user for access, blocking the app until they answer.
    /// The dock shouldn't do that on its own, least of all at first launch.
    private func hopOnArrivals() async {
        guard FolderListing.isBrowsable(folder.url) else { return }
        var arrivals = FolderArrivals()
        while !Task.isCancelled {
            if let count = await entryCount(), arrivals.update(count: count, at: .now) {
                // One hop: a launch bounce whose launch ended as it started.
                arrivalHop = LaunchBounce(start: .now, launchEnd: .now)
                try? await Task.sleep(for: .seconds(LaunchBounce.hopDuration))
                arrivalHop = nil
            }
            try? await Task.sleep(for: Self.arrivalCheckInterval, tolerance: .seconds(1))
        }
    }

    /// Off the main actor, since a folder on a network drive can be slow to answer.
    private func entryCount() async -> Int? {
        let url = folder.url
        return await Task.detached(priority: .utility) { FolderArrivals.entryCount(of: url) }.value
    }
}

// MARK: - Spacer

struct SpacerItemView: View {
    let item: DockItem
    let spacer: SpacerItem
    let controller: DockController

    @Environment(DockStore.self) private var store
    @Environment(\.dockIconSize) private var iconSize
    @Environment(\.dockEdge) private var edge

    var body: some View {
        // An icon thick, and its ideal length along the dock, stretching to fill its slot
        // when magnified.
        let length = spacer.size == .small ? iconSize * 0.3 : iconSize * 0.7
        let vertical = edge.isVertical
        Color.clear
            .frame(
                minWidth: vertical ? iconSize : 0,
                idealWidth: vertical ? iconSize : length,
                maxWidth: vertical ? iconSize : .infinity,
                minHeight: vertical ? 0 : iconSize,
                idealHeight: vertical ? length : iconSize,
                maxHeight: vertical ? .infinity : iconSize
            )
            .contentShape(Rectangle())
            .accessibilityElement()
            .accessibilityLabel("Spacer")
            .accessibilityHint("Empty space")
            .contextMenu {
                Text("Spacer")
                Divider()
                Button(spacer.size == .small ? "Make Regular" : "Make Small") {
                    var updated = item
                    updated.kind = .spacer(SpacerItem(size: spacer.size == .small ? .regular : .small))
                    store.updateItem(updated)
                }
                Button("Remove from Dock", role: .destructive) { store.remove(id: item.id) }
                Divider()
                // Spacers are the easiest empty area to hit, so expose the dock menu here too.
                DockBackgroundMenu(controller: controller, anchor: item.id)
            }
    }
}

// MARK: - Widget

struct WidgetItemView: View {
    let item: DockItem
    let instance: WidgetInstance
    let controller: DockController

    @Environment(DockStore.self) private var store
    @Environment(WidgetRegistry.self) private var registry
    @Environment(DockShellState.self) private var shellState
    @Environment(\.dockIconSize) private var iconSize
    @Environment(\.dockEdge) private var edge

    @State private var showingPopout = false

    private var hasPopout: Bool { registry.popout(for: instance) != nil }

    private var updater: WidgetSettingsUpdater {
        WidgetSettingsUpdater(id: item.id, store: store)
    }

    var body: some View {
        MagnifiedWidgetTile(itemID: item.id, content: registry.view(for: instance), updater: updater)
            .padding(edge.facingSide, DockRowMetrics.indicatorRoom) // keep baseline aligned with apps
            .contentShape(Rectangle())
            .onTapGesture {
                guard hasPopout else { return }
                showingPopout.toggle()
            }
            .dockItemPopover(
                isPresented: $showingPopout, item: item.id, open: { if hasPopout { showingPopout = true } }
            ) {
                if let popout = registry.popout(for: instance) {
                    popout.environment(\.widgetUpdateSettings, updater)
                }
            }
            .widgetTileAccessibility(hasPopout: hasPopout) { showingPopout = true }
            .contextMenu {
                Text(registry.displayName(for: instance))
                Divider()
                if hasPopout {
                    Button("Open") { showingPopout = true }
                }
                Button("Duplicate") {
                    if let index = store.items.firstIndex(where: { $0.id == item.id }) {
                        store.insert(.widget(instance.typeID, settings: instance.settings), at: index + 1)
                    }
                }
                Divider()
                Button("Remove from Dock", role: .destructive) { store.remove(id: item.id) }
            }
    }
}

/// A widget's tile at the size the dock magnifies it to. Its own view, so that following the
/// magnification leaves the menu, popover, and gestures around the tile alone.
///
/// Magnified tiles are laid out again at the larger icon size rather than scaled up, so their
/// text and symbols are sharp. That's by far the costliest part of a pointer move, so while the
/// tile's size is changing it's done only at every `DockMagnification.tileScaleStep`, with the
/// small difference made up by scaling. Once the size holds still, the tile is laid out at
/// exactly that size.
private struct MagnifiedWidgetTile: View {
    let itemID: DockItem.ID
    let content: AnyView
    let updater: WidgetSettingsUpdater

    @Environment(DockShellState.self) private var shellState
    @Environment(\.dockIconSize) private var iconSize
    @Environment(\.dockEdge) private var edge
    @Environment(\.displayScale) private var displayScale

    /// The scale the tile is laid out at.
    @State private var scale = 1.0
    /// How far the resting tile's origin is past a whole pixel. The scaled view starts that much
    /// earlier, on the pixel, so the tile's parts round to the same pixels as without scaling.
    @State private var overhang = CGSize.zero
    @State private var settling = Settling()

    /// How long the size has to hold still before the tile is laid out at exactly that size.
    private static let settleDelay = Duration.milliseconds(80)

    /// Not observed: it changes with every pointer move.
    private final class Settling {
        var target = Placement()
        var task: Task<Void, Never>?
    }

    private nonisolated struct Placement: Equatable, Sendable {
        /// How far the dock has magnified the tile, read back from the size it lays it out at.
        var scale = 1.0
        var overhang = CGSize.zero
    }

    var body: some View {
        WidgetMagnifier(scale: scale, anchor: edge.unitPoint) {
            content
                .environment(\.dockIconSize, iconSize * scale)
                .environment(\.dockWidgetScale, scale)
                .environment(\.widgetUpdateSettings, updater)
                // Widgets that take drops (the AirDrop tile) are highlighted like the Trash.
                .dropTargetRing(
                    shown: shellState.dropTargetItemID == itemID,
                    cornerRadius: WidgetMetrics.cornerRadius(for: iconSize * scale))
        }
        .padding(EdgeInsets(top: overhang.height, leading: overhang.width, bottom: 0, trailing: 0))
        .visualEffect { [scale, overhang, iconSize, axis = edge.axis, anchor = edge.unitPoint] content, proxy in
            let size = CGSize(
                width: proxy.size.width - overhang.width, height: proxy.size.height - overhang.height)
            let target = DockMagnification.tileScale(height: axis.thickness(of: size), iconSize: iconSize)
            return content.scaleEffect(target / scale, anchor: anchor)
        }
        .padding(EdgeInsets(top: -overhang.height, leading: -overhang.width, bottom: 0, trailing: 0))
        .onGeometryChange(for: Placement.self) { [iconSize, displayScale, axis = edge.axis] proxy in
            let origin = proxy.frame(in: .global).origin
            func pastPixel(_ x: CGFloat) -> CGFloat { x - (x * displayScale).rounded(.down) / displayScale }
            // Tiles are an icon thick across the dock; that's what magnification grows.
            return Placement(
                scale: DockMagnification.tileScale(height: axis.thickness(of: proxy.size), iconSize: iconSize),
                overhang: CGSize(width: pastPixel(origin.x), height: pastPixel(origin.y)))
        } action: { target in
            settling.target = target
            layOut(at: DockMagnification.steppedTileScale(target.scale), overhang: overhang)
            settle()
        }
        // effect: a removed tile must not wait to be laid out again, and only its view knows it's gone.
        .onDisappear {
            settling.task?.cancel()
            settling.task = nil
        }
    }

    private func layOut(at newScale: Double, overhang newOverhang: CGSize) {
        guard newScale != scale || newOverhang != overhang else { return }
        // Animating this would leave the content trailing its tile.
        var transaction = Transaction(animation: nil)
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            scale = newScale
            overhang = newOverhang
        }
    }

    /// One task follows the size until it holds still, rather than one per pointer move.
    private func settle() {
        guard settling.task == nil else { return }
        settling.task = Task {
            var seen: Placement
            repeat {
                seen = settling.target
                try? await Task.sleep(for: Self.settleDelay)
                guard !Task.isCancelled else { return }
            } while settling.target != seen
            settling.task = nil
            layOut(at: seen.scale, overhang: seen.overhang)
        }
    }
}

/// Takes the size the dock proposes, but reports the tile's resting size when measured, so
/// magnifying a tile never changes the row the dock measures. The tile is drawn at its own
/// natural size (laid out at `scale`), centered on the baseline, never stretched.
nonisolated struct WidgetMagnifier: Layout {
    var scale: Double
    /// The side of the tile on the dock's baseline (see `DockSettings.Edge.unitPoint`).
    var anchor: UnitPoint

    func makeCache(subviews: Subviews) -> DockMagnification.RestingSizeTracker {
        DockMagnification.RestingSizeTracker()
    }

    /// The tracker must outlive scale changes: while magnified, it's the only record of the
    /// resting size.
    func updateCache(_ cache: inout DockMagnification.RestingSizeTracker, subviews: Subviews) {}

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout DockMagnification.RestingSizeTracker
    ) -> CGSize {
        let natural = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        let resting = cache.update(natural: natural, scale: scale)
        return CGSize(
            width: Self.length(proposal.width, or: resting.width),
            height: Self.length(proposal.height, or: resting.height))
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout DockMagnification.RestingSizeTracker
    ) {
        let point = CGPoint(x: bounds.minX + bounds.width * anchor.x, y: bounds.minY + bounds.height * anchor.y)
        for subview in subviews {
            subview.place(at: point, anchor: anchor, proposal: .unspecified)
        }
    }

    private static func length(_ proposed: CGFloat?, or resting: CGFloat) -> CGFloat {
        guard let proposed, proposed.isFinite else { return resting }
        return proposed
    }
}

extension View {
    /// Keeps the tile's own label and value, and adds an Open action when the widget has
    /// a popover. The shell used to set the widget's display name here, which could cover
    /// the sentence the tile speaks.
    @ViewBuilder
    func widgetTileAccessibility(hasPopout: Bool, open: @escaping () -> Void) -> some View {
        let combined = accessibilityElement(children: .combine)
        if hasPopout {
            combined
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Shows more")
                .accessibilityAction(.default, open)
        } else {
            combined
        }
    }
}
