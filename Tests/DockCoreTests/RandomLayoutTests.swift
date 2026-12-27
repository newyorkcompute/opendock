import Foundation
import RandomInputs
import Testing

@testable import DockCore

/// Layout files nobody would write by hand. Each either fails to load or loads as a layout the
/// dock can show, and nothing crashes on the way.
@MainActor
@Suite("Random layouts")
struct RandomLayoutTests {
    private let schemas = [
        "clock": WidgetSettingsSchema([
            WidgetSettingKey("size", type: .integer(1 ... 9), default: "3", summary: "A size."),
            WidgetSettingKey("ratio", type: .number(-1 ... 1), default: "", summary: "A ratio."),
            WidgetSettingKey("zone", type: .timeZone, default: "", summary: "A zone."),
            WidgetSettingKey("style", type: .choice(["a", "b"]), default: "a", summary: "A style."),
        ])
    ]

    @Test func aFileLoadsAsALayoutTheDockCanShowOrNotAtAll() throws {
        var loaded = 0
        let seeds = RandomInputs.seeds(500)
        for seed in seeds {
            var random = RandomInputs(seed: seed)
            var data = try JSONSerialization.data(withJSONObject: document(&random), options: .sortedKeys)
            if random.chance(0.2) { data = random.damaged(data) }
            guard let document = try? DockStorage.decode(data, widgetSchemas: schemas) else { continue }
            loaded += 1
            check(document, seed)
            #expect(try DockStorage.decode(DockStorage.encode(document)) == document, "seed \(seed)")
        }
        #expect(loaded > seeds.count / 4, "too few files load for this to test much")
    }

    @Test func editsKeepTheLayoutUsable() throws {
        for seed in RandomInputs.seeds(100) {
            var random = RandomInputs(seed: seed)
            let data = try JSONSerialization.data(withJSONObject: document(&random), options: .sortedKeys)
            guard var document = try? DockStorage.decode(data) else { continue }
            for _ in 0 ..< 20 {
                edit(&document, &random)
                check(document, seed)
            }
        }
    }

    private func check(_ document: DockDocument, _ seed: Int) {
        let ids = document.profiles.map(\.id)
        #expect(ids.contains(document.activeProfileID), "seed \(seed)")
        #expect(Set(ids).count == ids.count, "seed \(seed): two profiles share an ID")
        let items = document.profiles.flatMap(\.items)
        #expect(Set(items.map(\.id)).count == items.count, "seed \(seed): two items share an ID")
        for profile in document.profiles {
            #expect(profile.items.dropLast().allSatisfy { !$0.isTrash }, "seed \(seed): the Trash isn't last")
        }
        #expect(DockSettings.iconSizeRange.contains(document.settings.iconSize), "seed \(seed)")
        #expect(DockSettings.autoHideDelayRange.contains(document.settings.autoHideDelay), "seed \(seed)")
        #expect(DockSettings.recentAppsCountRange.contains(document.settings.recentAppsCount), "seed \(seed)")
        #expect((1 ... 2).contains(document.settings.peakMagnification), "seed \(seed)")
        for url in items.compactMap({ $0.appItem?.url ?? $0.folderItem?.url }) {
            #expect(url.isFileURL, "seed \(seed): \(url)")
        }
    }

    private func edit(_ document: inout DockDocument, _ random: inout RandomInputs) {
        let profile = random.pick(document.profiles).id
        let items = document.activeProfile.items
        let item = items.isEmpty ? UUID() : random.pick(items).id
        let place = random.pick([Int.min, -1, 0, 1, 3, items.count, Int.max])
        switch random.int(0 ... 11) {
        case 0: document.addProfile(named: random.chance(0.5) ? random.text() : nil)
        case 1: document.duplicateProfile(profile)
        case 2: document.deleteProfile(profile)
        case 3: document.renameProfile(profile, to: random.text())
        case 4: document.moveProfile(profile, by: random.int(-5 ... 5))
        case 5: document.activateProfile(profile)
        case 6: document.activeProfile.insert(.trash(), at: place)
        case 7: document.activeProfile.insert(.widget(random.text()), at: place)
        case 8: document.activeProfile.move(id: item, to: place)
        case 9:
            if !items.isEmpty { document.activeProfile.move(id: item, before: random.pick(items).id) }
        case 10: document.activeProfile.remove(id: item)
        default:
            document.settings.focusRules.setProfile(profile, for: "work")
            if let next = document.profileForFocusChange(to: random.chance(0.5) ? "work" : nil) {
                document.activateProfile(next)
            }
        }
    }

    // MARK: Files

    /// Few enough IDs that some of them clash.
    private func id(_ random: inout RandomInputs) -> String {
        "00000000-0000-0000-0000-0000000000\(random.int(10 ... 40))"
    }

    private func document(_ random: inout RandomInputs) -> [String: Any] {
        let hotKey: [String: Any] = ["keyCode": random.int(-1 ... 70_000), "modifiers": random.int(-1 ... 20)]
        let settings: [String: Any] = [
            "edge": random.pick(["left", "bottom", "top"]), "iconSize": random.number(),
            "autoHideDelay": random.number(), "magnification": random.number(),
            "recentAppsCount": random.pick([Int.min, 0, 3, Int.max]), "nextProfileHotKey": random.damaged(hotKey),
            "focusRules": ["profileByMode": ["work": id(&random), "sleep": random.text()]],
        ]
        return random.damaged([
            "version": random.pick([1, 2, 2, 2, 2, 3, Int.min]),
            "profiles": random.list(upTo: 4) { random in
                random.orJunk(
                    [
                        "id": id(&random), "name": random.text(),
                        "items": random.list(upTo: 8) { random in random.orJunk(item(&random)) },
                    ], 0.02)
            },
            "activeProfileID": id(&random), "settings": random.damaged(settings),
            "recentApps": random.list(upTo: 25) { ["url": path(&$0)] },
        ])
    }

    private func item(_ random: inout RandomInputs) -> [String: Any] {
        let kind: [String: Any]
        switch random.int(0 ... 6) {
        case 0: kind = ["app": ["_0": random.damaged(["url": path(&random), "bundleIdentifier": random.text()])]]
        case 1: kind = ["folder": ["_0": random.damaged(["url": path(&random), "sortOrder": random.text()])]]
        case 2: kind = ["spacer": ["_0": ["size": random.pick(["small", "regular", "huge"])]]]
        case 3: kind = ["divider": [String: Any]()]
        case 4: kind = ["trash": [String: Any]()]
        case 5: kind = [random.text(): random.json()]
        default:
            let settings: [String: Any] = [
                "size": random.text(), "ratio": random.text(), "zone": random.text(), "style": random.text(),
            ]
            kind = ["widget": ["_0": ["typeID": "clock", "settings": random.damaged(settings)]]]
        }
        return random.damaged(["id": id(&random), "kind": kind])
    }

    private func path(_ random: inout RandomInputs) -> String {
        random.chance(0.7) ? "file:///Applications/App\(random.int(0 ... 30)).app/" : random.text()
    }
}

/// The same for what widgets keep in their settings, and for the sums that lay out the dock.
@Suite("Random widget values")
struct RandomValueTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York") ?? .gmt
        return calendar
    }

    @Test func anyCountdownDateCanBeShown() {
        let now = Date(timeIntervalSince1970: 1_798_237_325)
        let fields = ["0", "-1", "1", "02", "30", "12", "2026", "99999", "300000000000", "\(Int.max)", "x", ""]
        for seed in RandomInputs.seeds(1_000) {
            var random = RandomInputs(seed: seed)
            var text = (0 ..< 3).map { _ in random.pick(fields) }.joined(separator: "-")
            if random.chance(0.5) {
                text += "T" + random.list(upTo: 4) { $0.pick(fields) }.joined(separator: ":")
            }
            if random.chance(0.3) { text += random.text() }
            guard let target = CountdownTarget.parse(text, calendar: calendar) else { continue }
            let remaining = CountdownTarget.remaining(until: target, from: now)
            #expect(!TimerFormatting.compactCountdown(remaining).isEmpty, "\(text)")
            #expect(!TimerFormatting.longCountdown(remaining).isEmpty, "\(text)")
            #expect(CountdownTarget.isValid(CountdownTarget.storageValue(for: target)), "\(text)")
        }
    }

    @Test func anAlarmGoesOffWithinAWeekOfAnyMoment() throws {
        for seed in RandomInputs.seeds(500) {
            var random = RandomInputs(seed: seed)
            let schedule = AlarmSchedule(
                time: AlarmTime(hour: random.int(0 ... 23), minute: random.int(0 ... 59)),
                repeats: random.pick(AlarmRepeat.allCases))
            let now = Date(timeIntervalSince1970: Double(random.int(0 ... 4_000_000_000)))
            let next = try #require(schedule.nextFiring(after: now, calendar: calendar), "seed \(seed)")
            #expect(next > now && next.timeIntervalSince(now) <= 8 * 86_400, "seed \(seed)")
        }
    }

    @Test func aStickyNoteTakesAnyText() {
        for seed in RandomInputs.seeds(500) {
            var random = RandomInputs(seed: seed)
            let text = random.list(upTo: 40) { $0.text() }.joined()
            let stored = StickyNoteText.storageValue(for: text)
            #expect(StickyNoteText.storageValue(for: stored) == stored, "seed \(seed)")
            #expect(StickyNoteText.preview(of: stored).count <= StickyNoteText.previewLength + 1, "seed \(seed)")
            #expect(!StickyNoteText.countSummary(stored).isEmpty)
        }
    }

    @Test func anyRowOfItemsCanBeLaidOut() {
        for seed in RandomInputs.seeds(20) {
            var random = RandomInputs(seed: seed)
            let slots = random.list(upTo: 40) { random in
                DockMagnification.Slot(
                    width: random.chance(0.1) ? 0 : Double(random.int(1 ... 400)), growth: random.pick([0, 0.6, 1]))
            }
            let pointer = Double(random.int(-500 ... 5_000))
            let peak = Double(random.int(100 ... 200)) / 100
            let row = DockMagnification.row(slots, pointer: pointer, peakScale: peak, radius: 150)
            #expect((row.origins + row.widths).allSatisfy { $0.isFinite }, "seed \(seed)")
            #expect(row.scales.allSatisfy { (1 ... peak).contains($0) }, "seed \(seed)")

            let limit = random.int(0 ... slots.count)
            let index = DockReorder.insertionIndex(
                pointer: pointer, slots: slots.map(\.width), gapWidth: Double(random.int(0 ... 96)), limit: limit)
            #expect((0 ... limit).contains(index), "seed \(seed)")

            let length = DockFit.rowLength(slots, peakScale: peak, radius: 150)
            let size = DockFit.iconSize(current: 48, preferred: 64, length: length, available: 1_440)
            #expect((DockFit.minimumIconSize ... 64).contains(size), "seed \(seed)")
        }
    }
}
