import DockCore
import Foundation
import Testing

@testable import SystemServices

private func tile(_ url: String, type: Int = 15, kind: String = "file-tile", arrangement: Int? = nil) -> [String: Any] {
    var data: [String: Any] = ["file-data": ["_CFURLString": url, "_CFURLStringType": type]]
    data["arrangement"] = arrangement
    return ["tile-type": kind, "tile-data": data]
}

@Suite("Apple's Dock layout")
struct AppleDockLayoutTests {
    private let finder = AppleDockLayout.finder.normalizedPath

    private func paths(_ items: [DockItem]?) -> [String] {
        (items ?? []).compactMap { ($0.appItem?.url ?? $0.folderItem?.url)?.normalizedPath }
    }

    @Test func readsAppsInDockOrderAfterFinder() {
        let start = AppleDockLayout.start(
            apps: [
                tile("file:///System/Applications/Mail.app/"),
                tile("file:///Applications/Visual%20Studio%20Code.app/"),
                tile("/Applications/Safari.app", type: 0),
            ], others: [], exists: { _ in true })
        #expect(
            paths(start?.leading) == [
                finder, "/System/Applications/Mail.app", "/Applications/Visual Studio Code.app",
                "/Applications/Safari.app",
            ])
        #expect(start?.trailing.isEmpty == true)
    }

    @Test func readsFoldersAndFilesWithTheirSortOrder() {
        let start = AppleDockLayout.start(
            apps: [],
            others: [
                tile("file:///Users/me/Downloads/", kind: "directory-tile", arrangement: 2),
                tile("file:///Users/me/Projects/", kind: "directory-tile", arrangement: 4),
                tile("file:///Users/me/Plan.pdf"),
            ], exists: { _ in true })
        #expect(paths(start?.trailing) == ["/Users/me/Downloads", "/Users/me/Projects", "/Users/me/Plan.pdf"])
        #expect(start?.trailing.first?.isDivider == true)
        #expect(start?.trailing.compactMap(\.folderItem).map(\.sortOrder) == [.dateAdded, nil, nil])
    }

    @Test func keepsSpacers() {
        let start = AppleDockLayout.start(
            apps: [
                tile("file:///Applications/Notes.app/"),
                ["tile-type": "spacer-tile", "tile-data": [String: Any]()],
                ["tile-type": "small-spacer-tile"],
            ], others: [], exists: { _ in true })
        #expect(start?.leading.compactMap(\.spacerItem?.size) == [.regular, .small])
        #expect(start?.appCount == 2)
    }

    @Test func skipsMissingDuplicateAndUnusableTiles() {
        let start = AppleDockLayout.start(
            apps: [
                tile("file:///Applications/Notes.app/"),
                tile("file:///Applications/Notes.app"),
                tile("file:///Applications/Deleted.app/"),
                tile("file:///System/Library/CoreServices/Finder.app/"),
                tile("https://example.com/App.app"),
                ["tile-data": ["file-data": [String: Any]()]],
            ],
            others: [tile("https://example.com", kind: "url-tile")],
            exists: { !$0.path.contains("Deleted") })
        #expect(paths(start?.leading) == [finder, "/Applications/Notes.app"])
        #expect(start?.trailing.isEmpty == true)
    }

    @Test func isNilWithNothingPinned() {
        #expect(AppleDockLayout.start(apps: [], others: [], exists: { _ in true }) == nil)
        #expect(AppleDockLayout.start(apps: [["tile-type": "spacer-tile"]], others: [], exists: { _ in true }) == nil)
    }
}
