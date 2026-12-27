import Foundation
import Testing

@testable import ScriptedWidgetRuntime

/// Widget zips come from strangers, so each malformed or hostile one has to be refused with a
/// reason, never crash, and never write outside its folder.
@Suite("Scripted widget zips")
struct ZipTests {
    // MARK: Reading the directory

    @Test func readsEveryEntry() throws {
        let entries = try ScriptedZip.entries(
            in: StoredZip.archive(["a/": Data(), "a/main.js": Data("hi".utf8)]))
        #expect(entries.map(\.name) == ["a/", "a/main.js"])
        #expect(entries.map(\.isDirectory) == [true, false])
        #expect(entries.map(\.uncompressedSize) == [0, 2])
        #expect(entries.allSatisfy { !$0.isSymlink && $0.method == 0 })
    }

    @Test func readsAnArchiveWithAComment() throws {
        var archive = oneFile
        archive[archive.count - 2] = 5
        archive.append(Data("hello".utf8))
        #expect(try ScriptedZip.entries(in: archive).map(\.name) == ["a.txt"])
    }

    @Test(arguments: [Data(), Data("PK".utf8), Data(repeating: 0, count: 4096)])
    func refusesWhatIsNotAZip(_ data: Data) {
        #expect(throws: ScriptedWidgetError.installFailed("This isn't a zip archive.")) {
            try ScriptedZip.entries(in: data)
        }
    }

    /// Offsets are into the central directory's entry; see `Field`.
    @Test(
        arguments: [
            (Field.flags, [1, 0], "Encrypted archives aren't supported."),
            (.method, [12, 0], "The archive uses a compression OpenDock can't read."),
            (.compressedSize, [0xFF, 0xFF, 0xFF, 0xFF], "Zip64 archives aren't supported."),
            (.uncompressedSize, [0xFF, 0xFF, 0xFF, 0xFF], "Zip64 archives aren't supported."),
            (.signature, [0], "The archive's directory is incomplete."),
            (.nameLength, [0xFF, 0xFF], "The archive's directory is incomplete."),
            (.extraLength, [0xFF, 0xFF], "The archive's directory is incomplete."),
            (.name, [0xFF], "An archive entry's name isn't UTF-8."),
        ] as [(Field, [UInt8], String)])
    func refusesABadDirectoryEntry(field: Field, bytes: [UInt8], reason: String) {
        #expect(throws: ScriptedWidgetError.installFailed(reason)) {
            try ScriptedZip.entries(in: patched(field, bytes))
        }
    }

    @Test func refusesADirectoryPastTheEndOfTheFile() {
        var archive = oneFile
        // The directory's offset, in the last record.
        archive.replaceSubrange(archive.count - 6 ..< archive.count - 2, with: [0xFF, 0xFF, 0xFF, 0x7F])
        #expect(throws: ScriptedWidgetError.installFailed("The archive's directory is incomplete.")) {
            try ScriptedZip.entries(in: archive)
        }
    }

    @Test func survivesBeingCutOffAnywhere() {
        for length in 0 ..< oneFile.count {
            #expect(throws: ScriptedWidgetError.self) {
                try ScriptedZip.entries(in: oneFile.prefix(length))
            }
        }
    }

    // MARK: Names and limits

    @Test(arguments: ["", "/etc/passwd", "../x", "a/../../x", "a//x", "./x", "/", "..\\x", "C:x", "a\0b"])
    func rejectsANameThatCouldEscape(_ name: String) {
        #expect(ScriptedZip.rejection(of: name) != nil)
        #expect(throws: ScriptedWidgetError.self) {
            try ScriptedZip.validate([entry(name)], limits: .default)
        }
    }

    @Test(arguments: ["main.js", "folder/", "folder/icon.png", "..notes", "a..b/c"])
    func acceptsANameInsideTheWidget(_ name: String) {
        #expect(ScriptedZip.rejection(of: name) == nil)
    }

    @Test func rejectsASymlink() throws {
        // Unix mode 0o120777 sits in the upper half of the external attributes.
        let entries = try ScriptedZip.entries(in: patched(.externalAttributes, [0, 0, 0xFF, 0xA1]))
        #expect(entries.map(\.isSymlink) == [true])
        #expect(throws: ScriptedWidgetError.installFailed("The archive contains a symlink, a.txt.")) {
            try ScriptedZip.validate(entries, limits: .default)
        }
    }

    @Test func rejectsADuplicateName() {
        #expect(throws: ScriptedWidgetError.installFailed("The archive lists a.txt more than once.")) {
            try ScriptedZip.validate([entry("a.txt"), entry("a.txt")], limits: .default)
        }
    }

    @Test func capsTheUnpackedSizeAcrossEntries() throws {
        var limits = ScriptedWidgetLimits()
        limits.maxPackageBytes = 10
        try ScriptedZip.validate([entry("a", size: 5), entry("b", size: 5)], limits: limits)
        #expect(
            throws: ScriptedWidgetError.installFailed("The archive is 11 bytes; the most a widget may be is 10.")
        ) {
            try ScriptedZip.validate([entry("a", size: 5), entry("b", size: 6)], limits: limits)
        }
    }

    // MARK: Extracting

    @Test func extractsNestedFiles() throws {
        let directory = try SampleWidget.makeTemporaryDirectory()
        let archive = StoredZip.archive(["a/": Data(), "a/b/c.txt": Data("deep".utf8), "top": Data("up".utf8)])
        try ScriptedZip.extract(archive, entries: ScriptedZip.entries(in: archive), to: directory)
        #expect(try Data(contentsOf: directory.appendingPathComponent("a/b/c.txt")) == Data("deep".utf8))
        #expect(try Data(contentsOf: directory.appendingPathComponent("top")) == Data("up".utf8))
    }

    @Test func refusesEntriesThatDoNotMatchTheFile() throws {
        let good = try #require(ScriptedZip.entries(in: oneFile).first)
        var deflated = good
        deflated.method = 8
        var uneven = good
        uneven.uncompressedSize += 1
        var tooLong = good
        tooLong.compressedSize = 10_000
        tooLong.uncompressedSize = 10_000
        var misplaced = good
        misplaced.localHeaderOffset = 3
        var pastTheEnd = good
        pastTheEnd.localHeaderOffset = 10_000
        var escaping = good
        escaping.name = "../../a.txt"
        for bad in [deflated, uneven, tooLong, misplaced, pastTheEnd, escaping] {
            let directory = try SampleWidget.makeTemporaryDirectory()
            #expect(throws: ScriptedWidgetError.self) {
                try ScriptedZip.extract(oneFile, entries: [bad], to: directory)
            }
            #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
        }
    }

    /// Another tool would unpack this as "b.txt", which the checks never saw.
    @Test func usesTheNameThatWasChecked() throws {
        var archive = oneFile
        archive.replaceSubrange(30 ..< 35, with: Data("b.txt".utf8))
        let directory = try SampleWidget.makeTemporaryDirectory()
        try ScriptedZip.extract(archive, entries: ScriptedZip.entries(in: archive), to: directory)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["a.txt"])
    }

    #if canImport(Compression)
        /// "hello " 20 times.
        private let deflatedHello = Data([0xCB, 0x48, 0xCD, 0xC9, 0xC9, 0x57, 0xC8, 0xA0, 0x3B, 0x09, 0x00])

        private func inflated(_ bytes: Data, size: Int) throws -> Data {
            let archive = StoredZip.archive(["a.txt": bytes])
            var entry = try #require(ScriptedZip.entries(in: archive).first)
            entry.method = 8
            entry.uncompressedSize = size
            let directory = try SampleWidget.makeTemporaryDirectory()
            try ScriptedZip.extract(archive, entries: [entry], to: directory)
            return try Data(contentsOf: directory.appendingPathComponent("a.txt"))
        }

        @Test func extractsADeflatedFile() throws {
            #expect(try inflated(deflatedHello, size: 120) == Data(String(repeating: "hello ", count: 20).utf8))
            #expect(try inflated(Data([0x03, 0x00]), size: 0) == Data())
        }

        /// The size cap adds up the sizes in the directory, so a file may not unpack to more.
        @Test(arguments: [0, 1, 119, 121, 5_000]) func refusesADeflatedFileThatLiesAboutItsSize(_ size: Int) {
            #expect(throws: ScriptedWidgetError.installFailed("The archive's sizes don't match for a.txt.")) {
                try inflated(deflatedHello, size: size)
            }
        }

        @Test func refusesDamagedCompression() {
            #expect(throws: ScriptedWidgetError.self) { try inflated(Data(repeating: 0xFF, count: 40), size: 120) }
            #expect(throws: ScriptedWidgetError.self) { try inflated(deflatedHello.prefix(5), size: 120) }
        }
    #endif

    // MARK: Helpers

    /// Offsets of fields in a central directory entry.
    enum Field: Int, Sendable {
        case signature = 0
        case flags = 8
        case method = 10
        case compressedSize = 20
        case uncompressedSize = 24
        case nameLength = 28
        case extraLength = 30
        case externalAttributes = 38
        case name = 46
    }

    private let oneFile = StoredZip.archive(["a.txt": Data("hello".utf8)])

    /// `oneFile` with `bytes` written over a field of its directory entry, which follows the
    /// 30-byte local header, the 5-byte name, and the 5 bytes of content.
    private func patched(_ field: Field, _ bytes: [UInt8]) -> Data {
        var archive = oneFile
        let start = 40 + field.rawValue
        archive.replaceSubrange(start ..< start + bytes.count, with: bytes)
        return archive
    }

    private func entry(_ name: String, size: Int = 1) -> ScriptedZipEntry {
        ScriptedZipEntry(
            name: name, method: 0, compressedSize: size, uncompressedSize: size, localHeaderOffset: 0,
            isDirectory: name.hasSuffix("/"), isSymlink: false)
    }
}
