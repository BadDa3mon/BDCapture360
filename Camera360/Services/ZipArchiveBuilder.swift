import Foundation

enum ZipArchiveBuilder {
    struct Entry {
        let sourceURL: URL
        let zipPath: String
    }

    static func createArchive(at destinationURL: URL, entries: [Entry]) throws {
        let fm = FileManager.default
        if fm.fileExists(atPath: destinationURL.path) {
            try fm.removeItem(at: destinationURL)
        }
        fm.createFile(atPath: destinationURL.path, contents: nil)

        let handle = try FileHandle(forWritingTo: destinationURL)
        defer {
            try? handle.close()
        }

        var centralDirectory = Data()
        var offset: UInt32 = 0

        for entry in entries {
            let fileData = try Data(contentsOf: entry.sourceURL, options: .mappedIfSafe)
            let nameData = Data(entry.zipPath.utf8)
            let crc = CRC32.checksum(fileData)
            let fileSize = UInt32(fileData.count)
            let (dosTime, dosDate) = dosDateTime(for: entry.sourceURL)

            var localHeader = Data()
            localHeader.appendLE(UInt32(0x04034b50))
            localHeader.appendLE(UInt16(20))
            localHeader.appendLE(UInt16(0))
            localHeader.appendLE(UInt16(0))
            localHeader.appendLE(dosTime)
            localHeader.appendLE(dosDate)
            localHeader.appendLE(crc)
            localHeader.appendLE(fileSize)
            localHeader.appendLE(fileSize)
            localHeader.appendLE(UInt16(nameData.count))
            localHeader.appendLE(UInt16(0))

            try handle.write(contentsOf: localHeader)
            try handle.write(contentsOf: nameData)
            try handle.write(contentsOf: fileData)

            var centralHeader = Data()
            centralHeader.appendLE(UInt32(0x02014b50))
            centralHeader.appendLE(UInt16(20))
            centralHeader.appendLE(UInt16(20))
            centralHeader.appendLE(UInt16(0))
            centralHeader.appendLE(UInt16(0))
            centralHeader.appendLE(dosTime)
            centralHeader.appendLE(dosDate)
            centralHeader.appendLE(crc)
            centralHeader.appendLE(fileSize)
            centralHeader.appendLE(fileSize)
            centralHeader.appendLE(UInt16(nameData.count))
            centralHeader.appendLE(UInt16(0))
            centralHeader.appendLE(UInt16(0))
            centralHeader.appendLE(UInt16(0))
            centralHeader.appendLE(UInt16(0))
            centralHeader.appendLE(UInt32(0))
            centralHeader.appendLE(offset)
            centralHeader.append(nameData)
            centralDirectory.append(centralHeader)

            offset += UInt32(localHeader.count + nameData.count + fileData.count)
        }

        let centralOffset = offset
        try handle.write(contentsOf: centralDirectory)
        offset += UInt32(centralDirectory.count)

        var endOfCentralDirectory = Data()
        endOfCentralDirectory.appendLE(UInt32(0x06054b50))
        endOfCentralDirectory.appendLE(UInt16(0))
        endOfCentralDirectory.appendLE(UInt16(0))
        endOfCentralDirectory.appendLE(UInt16(entries.count))
        endOfCentralDirectory.appendLE(UInt16(entries.count))
        endOfCentralDirectory.appendLE(UInt32(centralDirectory.count))
        endOfCentralDirectory.appendLE(centralOffset)
        endOfCentralDirectory.appendLE(UInt16(0))
        try handle.write(contentsOf: endOfCentralDirectory)
    }

    private static func dosDateTime(for fileURL: URL) -> (UInt16, UInt16) {
        let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path)
        let modified = (attrs?[.modificationDate] as? Date) ?? Date()
        let calendar = Calendar(identifier: .gregorian)
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: modified)

        let year = min(max((comps.year ?? 1980), 1980), 2107)
        let month = min(max((comps.month ?? 1), 1), 12)
        let day = min(max((comps.day ?? 1), 1), 31)
        let hour = min(max((comps.hour ?? 0), 0), 23)
        let minute = min(max((comps.minute ?? 0), 0), 59)
        let second = min(max((comps.second ?? 0), 0), 59)

        let dosTime = UInt16((hour << 11) | (minute << 5) | (second / 2))
        let dosDate = UInt16(((year - 1980) << 9) | (month << 5) | day)
        return (dosTime, dosDate)
    }
}

private enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { value in
        var c = UInt32(value)
        for _ in 0..<8 {
            c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : (c >> 1)
        }
        return c
    }

    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            let index = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = CRC32.table[index] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }
}

private extension Data {
    mutating func appendLE<T: FixedWidthInteger>(_ value: T) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { buffer in
            append(buffer.bindMemory(to: UInt8.self))
        }
    }
}
