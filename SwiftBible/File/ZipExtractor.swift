//
//  ZipExtractor.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-11-26.
//

import Foundation

/// Zip extraction custom implementation tailored for 
nonisolated enum ZipExtractor {

    private static let localHeaderSignature: UInt32 = 0x04034b50

    // MARK: EndOfCentralDirectory

    /// See ListenTimeline.SegmentStart
    struct EndOfCentralDirectory: Equatable {
        let entryCount: Int
        let centralDirectoryOffset: Int
    }

    /// Build from Data
    static func endOfCentralDirectory(in data: Data) throws -> EndOfCentralDirectory {
        // ensure data is 22 bytes or longer
        guard data.count >= 22 else {
            throw ZipExtractorError.notAZip
        }

        // ensure signature is valid
        let lowerBound = Swift.max(0, data.count - 22 - 65_535)
        var found: Int?
        for i in stride(from: data.count - 22, through: lowerBound, by: -1) {
            if try data.uint32(at: i) == 0x06054b50 {
                found = i
                break
            }
        }
        guard let eocd = found else {
            throw ZipExtractorError.notAZip
        }

        let entryCount = try data.uint16(at: eocd + 10)
        let centralDirectoryOffset = try data.uint32(at: eocd + 16)

        return EndOfCentralDirectory(
            entryCount: Int(entryCount),
            centralDirectoryOffset: Int(centralDirectoryOffset)
        )
    }

    // MARK: Entry

    /// One file or folder listed in the central directory
    struct Entry: Equatable {
        let name: String
        let method: Int
        let compressedSize: Int
        let uncompressedSize: Int
        let localHeaderOffset: Int
    }

    /// Read every central directory entry, starting at the offset from the end record
    static func entries(in data: Data) throws -> [Entry] {
        let eocd = try endOfCentralDirectory(in: data)
        var entries: [Entry] = []
        var offset = eocd.centralDirectoryOffset

        for _ in 0..<eocd.entryCount {
            guard try data.uint32(at: offset) == 0x02014b50 else {
                throw ZipExtractorError.badEntry
            }

            // Field positions are from central directory header layout
            let method = try data.uint16(at: offset + 10)
            let compressedSize = try data.uint32(at: offset + 20)
            let uncompressedSize = try data.uint32(at: offset + 24)
            let nameLength = Int(try data.uint16(at: offset + 28))
            let extraLength = Int(try data.uint16(at: offset + 30))
            let commentLength = Int(try data.uint16(at: offset + 32))
            let localHeaderOffset = try data.uint32(at: offset + 42)
            let name = try data.string(at: offset + 46, length: nameLength)

            entries.append(Entry(
                name: name,
                method: Int(method),
                compressedSize: Int(compressedSize),
                uncompressedSize: Int(uncompressedSize),
                localHeaderOffset: Int(localHeaderOffset)
            ))

            // 46-byte fixed header, then name, extra field, and comment
            offset += 46 + nameLength + extraLength + commentLength
        }

        return entries
    }

    /// Final path destination for extraction
    static func destination(for name: String,
                            in root: URL) throws -> URL {
        let finalUrl = URL(fileURLWithPath: name, relativeTo: root)
        let urlPathString = finalUrl.path(percentEncoded: false) // only .path drops trailing /
        let rootPathString = root.path(percentEncoded: false) // only .path drops trailing /

        // ensure final url starts with the root path
        guard urlPathString.hasPrefix(rootPathString) else {
            throw ZipExtractorError.unsafePath
        }

        return finalUrl
    }

    /// Raw (still compressed) bytes of an entry -- found after its local header
    static func contents(of entry: Entry,
                         in data: Data) throws -> Data {
        // ensure we have the 4-byte signature first
        let localHeaderOffset = entry.localHeaderOffset
        guard try data.uint32(at: localHeaderOffset) == Self.localHeaderSignature else {
            throw ZipExtractorError.badEntry
        }

        // Local header has its own name and extra lengths
        // Extra field can differ from the central directory's
        let nameLengthOffset = localHeaderOffset + 26 // 2 byte name length @ +26
        let extraLengthOffset = localHeaderOffset + 28 // 2 byte extra length @ +28
        let nameExtraFileBytesOffset = localHeaderOffset + 30

        let nameLength = Int(try data.uint16(at: nameLengthOffset))
        let extraLength = Int(try data.uint16(at: extraLengthOffset))

        // 30-byte fixed header, then name and extra field, then file data
        let start = nameExtraFileBytesOffset + nameLength + extraLength
        let end = start + entry.compressedSize
        guard end <= data.count else {
            throw ZipExtractorError.readPastEnd
        }

        // offsets count from the start of this Data, which may be a slice
        let dataSubrange = (data.startIndex + start)..<(data.startIndex + end)
        return data.subdata(in: dataSubrange)
    }

    /// Uncompressed bytes of an entry
    static func uncompressedContents(of entry: Entry,
                                     in data: Data) throws -> Data {
        // we only support as-is (0) or deflate (8)
        guard entry.method == 0 || entry.method == 8 else {
            throw ZipExtractorError.unsupportedMethod
        }

        // retrieve compressed contents first
        let compressedData = try self.contents(of: entry, in: data)
        var finalData: Data

        // if as-is, return immediately; if deflate, decompress + return
        if entry.method == 0 {
            finalData = compressedData
        } else {
            let compressedNSData = NSData(data: compressedData) // "as NSData" also works
            let uncompressedNSData = try compressedNSData.decompressed(using: .zlib) // this is deflate
            finalData = uncompressedNSData as Data
        }

        // final validation
        guard entry.uncompressedSize == finalData.count else {
            throw ZipExtractorError.sizeMismatch
        }
        return finalData
    }

    /// - zipURL: location of zip on disk
    /// - root: folder that may/may not exist yet
    static func extract(zipAt zipURL: URL,
                        to root: URL) throws {
        // keep file on disk and load as needed rather than loading entire zip into memory
        let zipData = try Data(contentsOf: zipURL, options: .alwaysMapped)
        let entries = try self.entries(in: zipData)

        // used for directory creation
        let fileManager: FileManager = .default

        // validate destination names FIRST; throw if ANY are unsafe
        let destinations = try entries.map { try self.destination(for: $0.name, in: root) }

        // then, loop each valid entry & extract it
        for (entry, destinationURL) in zip(entries, destinations) {
            // folder entry -- create then skip to next entry
            if destinationURL.hasDirectoryPath {
                try fileManager.createDirectory(at: destinationURL,
                                                withIntermediateDirectories: true)
                continue
            }
            // file entry
            try fileManager.createDirectory(at: destinationURL.deletingLastPathComponent(),
                                            withIntermediateDirectories: true)

            // decompress data + write to destination path
            let data = try self.uncompressedContents(of: entry,
                                                     in: zipData)
            try data.write(to: destinationURL,
                           options: .atomic)
        }
    }
}

/// Error definitions for ZipExtractor
nonisolated enum ZipExtractorError: Error, Equatable {
    case readPastEnd
    case notAZip
    case badEntry
    case unsafePath
    /// we only support as-is (0) or deflate (8)
    case unsupportedMethod
    case sizeMismatch
}

// MARK: Data Extensions

/// Extend Data with our custom logic
nonisolated extension Data {

    // C# byte == Swift UInt8

    /// If offset is negative OR bytes would run past end, this throws .readPastEnd;
    /// else, combine bytes (low first)
    func uint16(at offset: Int) throws -> UInt16 {
        guard offset >= 0 && offset + 2 <= count else {
            throw ZipExtractorError.readPastEnd
        }
        // 8 bits in a byte; need 2 bytes for UInt16 (16-BIT)
        // Grab byte 1, then byte 2 shifted left by 8
        // Shifting a UInt8 left by 8 pushes the bits out and leaves 0, so we need to convert
        //   before shifting... UInt8's shifted left by 8 lose all their bits and become 0
        let i = startIndex + offset
        return UInt16(self[i])      // self[i] is UInt8 (byte 1)
        | UInt16(self[i + 1]) << 8  // byte 2 (shifted)
    }

    /// If offset is negative OR bytes would run past end, this throws .readPastEnd;
    /// else, combine bytes (low first)
    func uint32(at offset: Int) throws -> UInt32 {
        guard offset >= 0 && offset + 4 <= self.count else {
            throw ZipExtractorError.readPastEnd
        }
        // 8 bits in a byte; need 4 bytes for UInt32 (32-BIT)
        // Grab byte 1, then byte 2 shifted left by 8, b3 by 16, b4 by 24
        // Shifting a UInt8 left by 8 pushes the bits out and leaves 0, so we need to convert
        //   before shifting... UInt8's shifted left by 8 lose all their bits and become 0
        let i = startIndex + offset
        return UInt32(self[i])      // self[i] is UInt8 (byte 1)
        | UInt32(self[i + 1]) << 8  // byte 2 (shifted)
        | UInt32(self[i + 2]) << 16 // byte 3 (shifted)
        | UInt32(self[i + 3]) << 24 // byte 4 (shifted)
    }

    /// If offset is negative OR bytes would run past end, this throws .readPastEnd;
    /// else, decode `length` bytes as UTF-8
    func string(at offset: Int, length: Int) throws -> String {
        guard offset >= 0 && length >= 0 && offset + length <= count else {
            throw ZipExtractorError.readPastEnd
        }
        // offset counts from the start of this Data, which may be a slice
        let i = startIndex + offset
        return String(decoding: self[i..<(i + length)], as: UTF8.self)
    }
}
