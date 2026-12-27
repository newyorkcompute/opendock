import Foundation

/// Made-up input for tests that throw a lot of it at the code to see what breaks. The same seed
/// always makes the same input, so a failure comes back on every run.
public struct RandomInputs: RandomNumberGenerator {
    private var state: UInt64

    public init(seed: Int) {
        state = UInt64(bitPattern: Int64(seed))
    }

    /// The seeds a test goes through: `count`, or as many as `OPENDOCK_RANDOM_CASES` says for a
    /// longer search.
    public static func seeds(_ count: Int) -> Range<Int> {
        0 ..< (ProcessInfo.processInfo.environment["OPENDOCK_RANDOM_CASES"].flatMap(Int.init) ?? count)
    }

    /// SplitMix64.
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }

    // MARK: Choices

    public mutating func chance(_ probability: Double) -> Bool {
        Double.random(in: 0 ..< 1, using: &self) < probability
    }

    public mutating func int(_ range: ClosedRange<Int>) -> Int {
        Int.random(in: range, using: &self)
    }

    public mutating func pick<Element>(_ elements: [Element]) -> Element {
        elements[int(0 ... elements.count - 1)]
    }

    public mutating func list<Element>(
        upTo count: Int, _ element: (inout RandomInputs) -> Element
    ) -> [Element] {
        (0 ..< int(0 ... count)).map { _ in element(&self) }
    }

    // MARK: Values

    /// Mostly ordinary numbers, sometimes the ones that overflow or round badly.
    public mutating func number() -> Double {
        if chance(0.6) { return Double(int(-80 ... 800)) / 8 }
        return pick([
            0, -0.0, 0.5, 1, -1, 1e-300, 1e15, 9_007_199_254_740_992, 9.3e18, -9.3e18, 1.8e19, 1e100, 1e308, -1e308,
        ])
    }

    /// Fragments that mean something to a parser, a path or a text layout, stuck together.
    public mutating func text() -> String {
        list(upTo: 5) { $0.pick(Self.fragments) }.joined()
    }

    private static let fragments = [
        "a", "B", "com.example", "main.js", "7", "-1", "9223372036854775808", "1e400", "nan", "0x1p9", " ", ".", "..",
        "/", "../", "\\", ":", "-", "T", "Z", "#", "%00", "%2F", "*.", "@", "?", "{", "[", "\"", "\n", "\r\n", "\t",
        "\0", "é", "e\u{301}", "\u{301}", "\u{200D}", "\u{202E}", "\u{FEFF}", "👩‍👩‍👧", "مرحبا", "https://", "file://",
        "true",
    ]

    /// A relative path, often one that tries to leave its folder.
    public mutating func path() -> String {
        list(upTo: 6) { $0.pick(["a", "main.js", "..", ".", "/", "/", "../", "~", "\\", "\u{301}", "\0", " "]) }
            .joined()
    }

    /// Any JSON value, nested up to `depth` deep, for `JSONSerialization`.
    public mutating func json(depth: Int = 3) -> Any {
        switch int(0 ... (depth > 0 ? 6 : 4)) {
        case 0: return NSNull()
        case 1: return chance(0.5)
        case 2: return number()
        case 3: return pick([Int.max, Int.min, -1, 0, 1, 255, 65_536])
        case 4: return text()
        case 5: return list(upTo: 4) { $0.json(depth: depth - 1) }
        default:
            var object: [String: Any] = [:]
            for _ in 0 ..< int(0 ... 4) { object[text()] = json(depth: depth - 1) }
            return object
        }
    }

    /// What a scripted widget's `render()` could return.
    public mutating func tile() -> [String: Any] {
        let elements = list(upTo: 6) { $0.tileElement(depth: 4) }
        return damaged([
            "elements": elements, "refresh": number(), "minWidth": pick([0, 2.5, 8, -1, 1e308]),
        ])
    }

    private mutating func tileElement(depth: Int) -> Any {
        var element: [String: Any] = [
            "type": pick(["text", "number", "progress", "icon", "sparkline", "row", "column", "spacer", "new"]),
            "text": text(), "value": number(), "fraction": number(), "symbol": pick(["bolt.fill", text()]),
            "style": pick(["primary", "caption", "bar", "ring", "new"]), "samples": list(upTo: 8) { $0.number() },
            "capacity": pick([Int.min, 0, 60, Int.max]), "fractionDigits": pick([Int.min, -1, 2, Int.max]),
            "spacing": number(), "color": pick(["red", "#12345G", "#1A2B3C", ""]), "label": text(),
        ]
        if depth > 0 { element["children"] = list(upTo: 3) { $0.tileElement(depth: depth - 1) } }
        return orJunk(damaged(element), 0.02)
    }

    // MARK: Damage

    /// `value`, or now and then something else entirely.
    public mutating func orJunk(_ value: Any, _ probability: Double = 0.08) -> Any {
        chance(probability) ? json(depth: 2) : value
    }

    /// `object` with each key sometimes missing or holding junk.
    public mutating func damaged(_ object: [String: Any]) -> [String: Any] {
        var result: [String: Any] = [:]
        // Sorted, because a dictionary's own order changes from run to run.
        for key in object.keys.sorted() where !chance(0.04) {
            result[key] = object[key].map { orJunk($0) }
        }
        return result
    }

    /// `data` with a few bytes changed, inserted or removed, or its end cut off.
    public mutating func damaged(_ data: Data) -> Data {
        var bytes = [UInt8](data)
        for _ in 0 ..< int(1 ... 4) where !bytes.isEmpty {
            let index = int(0 ... bytes.count - 1)
            switch int(0 ... 4) {
            case 0, 1: bytes[index] = pick([0, 1, 0x7F, 0x80, 0xFF, UInt8(truncatingIfNeeded: next())])
            case 2: bytes.insert(UInt8(truncatingIfNeeded: next()), at: index)
            case 3: bytes.remove(at: index)
            default: bytes.removeLast(int(0 ... min(bytes.count, 40)))
            }
        }
        return Data(bytes)
    }
}
