import Foundation

/// What a new dock starts with around its widgets: the starter apps and Downloads, or a copy
/// of what's in Apple's Dock.
public struct DockStart: Hashable, Sendable {
    /// The apps, and any spacers between them, before the widgets.
    public let leading: [DockItem]
    /// The folders and files after the widgets, with the divider that sets them apart. Empty
    /// when there are none, so no divider is left on its own.
    public let trailing: [DockItem]

    public init(apps: [DockItem], folders: [DockItem]) {
        leading = apps
        trailing = folders.isEmpty ? [] : [.divider()] + folders
    }

    public var appCount: Int { leading.count { $0.appItem != nil } }
    public var folderCount: Int { trailing.count { $0.folderItem != nil } }

    /// A handful of common apps, and Downloads.
    public static func starter(fileManager: FileManager = .default) -> DockStart {
        let candidateApps = [
            "/System/Library/CoreServices/Finder.app",
            "/Applications/Safari.app",
            "/System/Applications/Mail.app",
            "/System/Applications/Messages.app",
            "/System/Applications/Calendar.app",
            "/System/Applications/Notes.app",
            "/System/Applications/Music.app",
            "/System/Applications/System Settings.app",
        ]
        let downloads = fileManager.urls(for: .downloadsDirectory, in: .userDomainMask).first
        return DockStart(
            apps: candidateApps.filter { fileManager.fileExists(atPath: $0) }
                .map { .app(at: URL(fileURLWithPath: $0)) },
            folders: downloads.map { [.folder(at: $0)] } ?? []
        )
    }
}

/// The two starts a fresh install can choose between until the welcome window is closed.
public struct DockStartChoice: Hashable, Sendable {
    public let starter: DockStart
    public let appleDock: DockStart
    /// The profile that was made from one of them.
    let profileID: DockProfile.ID
    public internal(set) var usesAppleDock: Bool

    var current: DockStart { usesAppleDock ? appleDock : starter }
}

extension DockProfile {
    /// Takes out what's left of `old` and puts `new` in its place. Everything else, such as
    /// the widgets and whatever the user added since, stays where it is.
    mutating func replaceStart(_ old: DockStart, with new: DockStart) {
        replaceItems(old.leading, with: new.leading, fallbackIndex: 0)
        replaceItems(old.trailing, with: new.trailing, fallbackIndex: pinnedItems.count)
    }

    private mutating func replaceItems(_ old: [DockItem], with new: [DockItem], fallbackIndex: Int) {
        let oldIDs = Set(old.map(\.id))
        let index = items.firstIndex { oldIDs.contains($0.id) } ?? fallbackIndex
        items.removeAll { oldIDs.contains($0.id) }
        let added = new.filter { item in
            if let app = item.appItem { return !containsApp(at: app.url) }
            if let folder = item.folderItem { return !containsFolder(at: folder.url) }
            return true
        }
        items.insert(contentsOf: added, at: min(index, items.count))
        keepTrashLast()
    }
}
