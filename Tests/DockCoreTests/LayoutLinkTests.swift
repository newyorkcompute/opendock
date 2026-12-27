import DockCore
import Foundation
import Testing

/// Layout files get shared, and clicking an item opens its URL.
@Suite("Links in layout files")
struct LayoutLinkTests {
    private func items(url: String) throws -> [DockItem] {
        let json = """
            {"version": 2, "activeProfileID": "6F0C9E4B-2B57-4C1F-9C55-3C7A8E1D0A01", "profiles": [{
              "id": "6F0C9E4B-2B57-4C1F-9C55-3C7A8E1D0A01", "name": "Shared", "items": [
                {"id": "0B0B6C2E-8F6E-4B8A-A3B1-7E6F0C1D2A01", "kind": {"app": {"_0": {"url": "\(url)"}}}},
                {"id": "0B0B6C2E-8F6E-4B8A-A3B1-7E6F0C1D2A02",
                 "kind": {"folder": {"_0": {"url": "\(url)", "customName": "Downloads"}}}},
                {"id": "0B0B6C2E-8F6E-4B8A-A3B1-7E6F0C1D2A03", "kind": {"divider": {}}}
              ]}]}
            """
        return try DockStorage.decode(Data(json.utf8)).activeProfile.items
    }

    @Test(
        arguments: [
            "https://evil.example/", "smb://evil.example/share", "shortcuts://run-shortcut?name=x",
            "file://evil.example/share/Safari.app", "Safari.app",
        ])
    func leavesOutItemsThatAreNotOnThisMac(_ url: String) throws {
        let items = try items(url: url)
        #expect(items.count == 1)
        #expect(items.first?.isDivider == true)
    }

    @Test(arguments: ["file:///Applications/Safari.app/", "file://localhost/Applications/Safari.app"])
    func keepsLocalFiles(_ url: String) throws {
        let items = try items(url: url)
        #expect(items.count == 3)
        #expect(items.first?.appItem?.url.path == "/Applications/Safari.app")
        #expect(items[1].folderItem?.displayName == "Downloads")
    }
}
