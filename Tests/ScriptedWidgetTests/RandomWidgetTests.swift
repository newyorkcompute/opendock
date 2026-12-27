import DockCore
import Foundation
import RandomInputs
import Testing

@testable import ScriptedWidgetRuntime

/// Widgets nobody would write by hand: what a stranger's script, manifest or zip could hold.
/// Each is refused with an error or comes out within the limits, and nothing crashes.
@Suite("Random scripted widgets")
struct RandomWidgetTests {
    // MARK: Tiles

    @Test func aTileIsRefusedOrWithinTheLimits() throws {
        let limits = ScriptedWidgetLimits.default
        var decoded = 0
        let seeds = RandomInputs.seeds(200)
        for seed in seeds {
            var random = RandomInputs(seed: seed)
            var data = try JSONSerialization.data(withJSONObject: random.tile(), options: .sortedKeys)
            if random.chance(0.2) { data = random.damaged(data) }
            do throws(ScriptedWidgetError) {
                let tile = try ScriptedTile.decode(data)
                decoded += 1
                #expect(tile.elementCount <= limits.maxElements, "seed \(seed)")
                #expect(tile.depth <= limits.maxDepth, "seed \(seed)")
                #expect((0 ... limits.maxMinWidth).contains(tile.minWidth ?? 0), "seed \(seed)")
                if let interval = ScriptedRefreshPolicy.interval(requested: tile.refresh) {
                    #expect(limits.refreshRange.contains(interval), "seed \(seed)")
                }
                _ = tile.defaultAccessibilityLabel
            } catch {
                #expect(!error.description.isEmpty && !error.shortDescription.isEmpty, "seed \(seed)")
            }
        }
        #expect(decoded > seeds.count / 10, "too few tiles decode for this to test much")
    }

    // MARK: Manifests

    @Test func aManifestIsRefusedOrSafeToUse() throws {
        let folder = URL(fileURLWithPath: "/widgets/one", isDirectory: true)
        var decoded = 0
        let seeds = RandomInputs.seeds(500)
        for seed in seeds {
            var random = RandomInputs(seed: seed)
            let data = try JSONSerialization.data(withJSONObject: manifest(&random), options: .sortedKeys)
            guard let manifest = try? ScriptedWidgetManifest.decode(random.chance(0.1) ? random.damaged(data) : data)
            else { continue }
            decoded += 1
            let script = folder.appendingPathComponent(manifest.main).standardizedFileURL.path
            #expect((script + "/").utf8.starts(with: "/widgets/one/".utf8), "seed \(seed): \(script)")
            for pattern in manifest.permissions.networkHosts {
                #expect(ScriptedHostAllowList.isValidPattern(pattern), "seed \(seed): \(pattern)")
            }
            // Whatever dock.json holds, the script gets a value it can use, and what it writes
            // back is valid.
            let stored = manifest.settings.reduce(into: [:]) { $0[$1.key.name] = random.text() }
            let settings = manifest.scriptSettings(from: stored)
            #expect(settings.count == manifest.settings.count, "seed \(seed)")
            for definition in manifest.settings {
                let input: ScriptedSettingsWrite.Input =
                    random.chance(0.6) ? .number(random.number()) : .string(random.text())
                let key = definition.key
                guard let written = try? ScriptedSettingsWrite.storedString(input, for: key.name, in: manifest)
                else { continue }
                #expect(key.isValid(written), "seed \(seed): \(key.name) = \(written)")
            }
        }
        #expect(decoded > seeds.count / 10, "too few manifests decode for this to test much")
    }

    private func manifest(_ random: inout RandomInputs) -> [String: Any] {
        let settings = random.list(upTo: 2) { random -> Any in
            random.damaged([
                "key": random.pick(["size", "showRing", "a1"]), "summary": "A setting.",
                "type": random.pick(["bool", "text", "choice", "integer", "number", "timeZone"]),
                "min": random.pick([-1e308, -10, 0]), "max": random.pick([10, 1e15, 9.3e18, 1e308]),
                "choices": ["a", "b"], "default": random.pick([true, 5, 1e300, "", "a"] as [Any]),
            ])
        }
        let hosts = random.list(upTo: 2) { $0.pick(["api.example.com", "*.example.com", "*.com", $0.text()]) }
        var object: [String: Any] = [
            "apiVersion": 1, "id": "com.example.one", "name": "One", "version": "1", "summary": "A widget.",
            "main": random.chance(0.4) ? "main.js" : random.path(), "settings": settings,
            "permissions": ["network": hosts],
        ]
        if random.chance(0.3) { object = random.damaged(object) }
        return object
    }

    // MARK: Zips

    @Test func aZipIsRefusedOrStaysInItsFolder() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let destination = root.appendingPathComponent("contents", isDirectory: true)
        var extracted = 0
        let seeds = RandomInputs.seeds(300)
        for seed in seeds {
            var random = RandomInputs(seed: seed)
            var files = ["manifest.json": Data("{}".utf8)]
            for _ in 0 ..< random.int(0 ... 3) {
                files[random.chance(0.5) ? "folder/\(random.int(0 ... 9)).js" : random.path()] = Data(
                    random.text().utf8)
            }
            var archive = StoredZip.archive(files)
            if random.chance(0.6) { archive = random.damaged(archive) }
            try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
            do throws(ScriptedWidgetError) {
                let entries = try ScriptedZip.entries(in: archive)
                try ScriptedZip.validate(entries, limits: .default)
                try ScriptedZip.extract(archive, entries: entries, to: destination)
                extracted += 1
            } catch {
                #expect(!error.description.isEmpty)
            }
            #expect(try FileManager.default.contentsOfDirectory(atPath: root.path) == ["contents"], "seed \(seed)")
            try FileManager.default.removeItem(at: destination)
        }
        #expect(extracted > seeds.count / 10, "too few zips extract for this to test much")
    }

    // MARK: Storage

    /// Including values nested about as deep as is allowed, and far deeper.
    @Test func whateverAScriptStoresCanBeReadBack() throws {
        let root = try SampleWidget.makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        for seed in RandomInputs.seeds(100) {
            var random = RandomInputs(seed: seed)
            let file = root.appendingPathComponent("\(seed).storage.json")
            var text = String(
                decoding: try JSONSerialization.data(
                    withJSONObject: random.json(depth: 4), options: [.fragmentsAllowed, .sortedKeys]), as: UTF8.self)
            if random.chance(0.3) {
                let depth = random.pick([60, 61, 62, 63, 64, 65, 500, 10_000])
                text = String(repeating: "[", count: depth) + text + String(repeating: "]", count: depth)
            }
            guard let value = ScriptedJSON.parse(text) else { continue }
            let storage = try ScriptedWidgetStorage(fileURL: file)
            guard (try? storage.set("key", value: value)) != nil else { continue }
            #expect(throws: Never.self, "seed \(seed)") {
                let reopened = try ScriptedWidgetStorage(fileURL: file)
                #expect(reopened.get("key") == value, "seed \(seed)")
            }
        }
    }
}
