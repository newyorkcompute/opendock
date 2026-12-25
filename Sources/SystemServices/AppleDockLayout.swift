import DockCore
import Foundation

/// What's pinned in Apple's Dock, read from its `com.apple.dock` preferences. Read-only:
/// OpenDock never changes Apple's Dock layout.
public enum AppleDockLayout {
    static let finder = URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")

    /// The apps, folders, files, and spacers pinned in Apple's Dock, or nil when there are
    /// none or the preferences can't be read.
    public static func read() -> DockStart? {
        let domain = "com.apple.dock" as CFString
        CFPreferencesAppSynchronize(domain)
        func tiles(_ key: String) -> [[String: Any]] {
            CFPreferencesCopyAppValue(key as CFString, domain) as? [[String: Any]] ?? []
        }
        return start(apps: tiles("persistent-apps"), others: tiles("persistent-others")) {
            FileManager.default.fileExists(atPath: $0.path)
        }
    }

    /// Finder first, since Apple's Dock always shows it, then everything else in Dock order,
    /// without duplicates or anything that no longer exists.
    static func start(
        apps: [[String: Any]], others: [[String: Any]], exists: (URL) -> Bool
    ) -> DockStart? {
        var seen: Set<String> = [finder.normalizedPath]
        func isNew(_ url: URL) -> Bool {
            exists(url) && seen.insert(url.normalizedPath).inserted
        }
        let pinnedApps = apps.compactMap { tile -> DockItem? in
            if let spacer = spacer(tile) { return spacer }
            guard let url = fileURL(tile), url.pathExtension == "app", isNew(url) else { return nil }
            return .app(at: url)
        }
        let pinnedOthers = others.compactMap { tile -> DockItem? in
            if let spacer = spacer(tile) { return spacer }
            guard let url = fileURL(tile), isNew(url) else { return nil }
            return DockItem(kind: .folder(FolderItem(url: url, sortOrder: sortOrder(tile))))
        }
        // A side with only spacers has nothing to space out.
        let hasApps = pinnedApps.contains { $0.appItem != nil }
        let hasOthers = pinnedOthers.contains { $0.folderItem != nil }
        guard hasApps || hasOthers else { return nil }
        return DockStart(
            apps: (exists(finder) ? [.app(at: finder)] : []) + (hasApps ? pinnedApps : []),
            folders: hasOthers ? pinnedOthers : []
        )
    }

    private static func spacer(_ tile: [String: Any]) -> DockItem? {
        switch tile["tile-type"] as? String {
        case "spacer-tile", "flex-spacer-tile": .spacer()
        case "small-spacer-tile": .spacer(.small)
        default: nil
        }
    }

    /// The local file a tile points to. Nil for web links and anything malformed.
    private static func fileURL(_ tile: [String: Any]) -> URL? {
        guard let data = tile["tile-data"] as? [String: Any],
            let file = data["file-data"] as? [String: Any],
            let string = file["_CFURLString"] as? String
        else { return nil }
        // `_CFURLStringType` 0 is a POSIX path; 15, what the Dock writes, is a URL string.
        let isPath = (file["_CFURLStringType"] as? Int) == 0
        let url = isPath ? URL(fileURLWithPath: string) : URL(string: string)
        guard let url, url.isFileURL else { return nil }
        return url.standardizedFileURL
    }

    /// The folder's "Sort by" in Apple's Dock. Nil, the default order, for Date Created (4),
    /// which OpenDock doesn't have.
    private static func sortOrder(_ tile: [String: Any]) -> FolderSortOrder? {
        guard let data = tile["tile-data"] as? [String: Any] else { return nil }
        return switch data["arrangement"] as? Int {
        case 1: .name
        case 2: .dateAdded
        case 3: .dateModified
        case 5: .kind
        default: nil
        }
    }
}
