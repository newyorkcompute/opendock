import Foundation

/// A stored-method zip, so the installer tests don't need `ditto`.
enum StoredZip {
    static func archive(_ files: [String: Data]) -> Data {
        var locals = Data()
        var central = Data()
        for name in files.keys.sorted() {
            let bytes = files[name] ?? Data()
            let nameData = Data(name.utf8)
            let local = localHeader(name: nameData, bytes: bytes)
            central.append(centralHeader(name: nameData, bytes: bytes, offset: locals.count))
            locals.append(local)
        }
        var archive = locals
        archive.append(central)
        archive.append(endRecord(count: files.count, centralSize: central.count, centralOffset: locals.count))
        return archive
    }

    private static func localHeader(name: Data, bytes: Data) -> Data {
        var data = Data()
        append(&data, 0x0403_4B50, width: 4)
        append(&data, 20, width: 2)
        append(&data, 0, width: 2)
        append(&data, 0, width: 2)
        append(&data, 0, width: 2)
        append(&data, 0, width: 2)
        append(&data, 0, width: 4)
        append(&data, bytes.count, width: 4)
        append(&data, bytes.count, width: 4)
        append(&data, name.count, width: 2)
        append(&data, 0, width: 2)
        data.append(name)
        data.append(bytes)
        return data
    }

    private static func centralHeader(name: Data, bytes: Data, offset: Int) -> Data {
        var data = Data()
        append(&data, 0x0201_4B50, width: 4)
        append(&data, 20, width: 2)
        append(&data, 20, width: 2)
        append(&data, 0, width: 2)
        append(&data, 0, width: 2)
        append(&data, 0, width: 2)
        append(&data, 0, width: 2)
        append(&data, 0, width: 4)
        append(&data, bytes.count, width: 4)
        append(&data, bytes.count, width: 4)
        append(&data, name.count, width: 2)
        append(&data, 0, width: 2)
        append(&data, 0, width: 2)
        append(&data, 0, width: 2)
        append(&data, 0, width: 2)
        append(&data, 0, width: 4)
        append(&data, offset, width: 4)
        data.append(name)
        return data
    }

    private static func endRecord(count: Int, centralSize: Int, centralOffset: Int) -> Data {
        var data = Data()
        append(&data, 0x0605_4B50, width: 4)
        append(&data, 0, width: 2)
        append(&data, 0, width: 2)
        append(&data, count, width: 2)
        append(&data, count, width: 2)
        append(&data, centralSize, width: 4)
        append(&data, centralOffset, width: 4)
        append(&data, 0, width: 2)
        return data
    }

    private static func append(_ data: inout Data, _ value: Int, width: Int) {
        for shift in 0 ..< width {
            data.append(UInt8((value >> (8 * shift)) & 0xFF))
        }
    }
}
