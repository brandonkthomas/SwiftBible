//
//  ZipExtractorTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-11-26.
//

import Foundation
import Testing
@testable import SwiftBible

struct ZipExtractorTests {

    // MARK: Reading Numbers (Step 5a)

    /// Zip stores numbers low byte first: bytes 0x34, 0x12 are the number 0x1234
    /// Offsets count from the start of the Data, even when it is a slice of a larger Data
    @Test func uint16ReadsLowByteFirst() throws {
        // each of these Data array items is 1 byte
        #expect(try Data([0x34, 0x12]).uint16(at: 0) == 0x1234)
        #expect(try Data([0x00, 0x34, 0x12]).uint16(at: 1) == 0x1234)

        // dropFirst() keeps the original indices: this slice's first byte is at index 1
        let slice = Data([0xFF, 0x34, 0x12]).dropFirst()
        #expect(try slice.uint16(at: 0) == 0x1234)
    }

    /// Four bytes, low byte first: "PK", 3, 4 is 0x04034B50, the signature of a zip file entry
    @Test func uint32ReadsLowByteFirst() throws {
        #expect(try Data([0x50, 0x4B, 0x03, 0x04]).uint32(at: 0) == 0x04034B50)
    }

    /// Reading bytes that are not there throws instead of crashing
    @Test func readingPastEndThrows() {
        #expect(throws: ZipExtractorError.readPastEnd) {
            try Data([0x01]).uint16(at: 0)
        }
        #expect(throws: ZipExtractorError.readPastEnd) {
            try Data([0x01, 0x02, 0x03, 0x04]).uint32(at: 1)
        }
        #expect(throws: ZipExtractorError.readPastEnd) {
            try Data([0x01, 0x02]).uint16(at: -1)
        }
    }

    // MARK: Finding the File List (Step 5b)

    /// With no comment, the end record is the last 22 bytes (335 - 22 = byte 313).
    /// It says the zip has 3 entries and the file list starts at byte 143
    @Test func endRecordGivesEntryCountAndFileListOffset() throws {
        let end = try ZipExtractor.endOfCentralDirectory(in: ZipFixtures.threeFiles)

        #expect(end == ZipExtractor.EndOfCentralDirectory(entryCount: 3, centralDirectoryOffset: 143))
    }

    /// A comment after the end record pushes it 23 bytes earlier (byte 107, not 130),
    /// so the search has to walk backward until it finds the "PK", 5, 6 signature
    @Test func endRecordIsFoundBeforeComment() throws {
        let end = try ZipExtractor.endOfCentralDirectory(in: ZipFixtures.withComment)

        #expect(end == ZipExtractor.EndOfCentralDirectory(entryCount: 1, centralDirectoryOffset: 51))
    }

    /// An empty zip is only the 22-byte end record: 0 entries, file list at byte 0
    @Test func emptyZipHasNoEntries() throws {
        let end = try ZipExtractor.endOfCentralDirectory(in: ZipFixtures.empty)

        #expect(end == ZipExtractor.EndOfCentralDirectory(entryCount: 0, centralDirectoryOffset: 0))
    }

    /// Data without the signature, or shorter than 22 bytes, is not a zip
    @Test func dataWithoutEndRecordIsNotAZip() {
        #expect(throws: ZipExtractorError.notAZip) {
            try ZipExtractor.endOfCentralDirectory(in: Data(repeating: 0, count: 100))
        }
        #expect(throws: ZipExtractorError.notAZip) {
            try ZipExtractor.endOfCentralDirectory(in: Data("Hello, zip.".utf8))
        }
        #expect(throws: ZipExtractorError.notAZip) {
            try ZipExtractor.endOfCentralDirectory(in: Data())
        }
    }

    // MARK: Reading the File List (Step 5c)

    /// File names are UTF-8 bytes; offsets count from the start of the Data, slices too
    @Test func stringReadsUTF8Bytes() throws {
        #expect(try Data("--readme.txt".utf8).string(at: 2, length: 10) == "readme.txt")

        let slice = Data("xHi".utf8).dropFirst()
        #expect(try slice.string(at: 0, length: 2) == "Hi")

        #expect(throws: ZipExtractorError.readPastEnd) {
            try Data("Hi".utf8).string(at: 1, length: 2)
        }
        #expect(throws: ZipExtractorError.readPastEnd) {
            try Data("Hi".utf8).string(at: -1, length: 1)
        }
    }

    /// The file list starts at byte 143 and holds 3 entries back to back
    /// (each is 46 bytes plus its name: 143, then 143 + 46 + 10 = 199, then 199 + 46 + 7 = 252).
    /// Method 0 is stored as-is; method 8 is deflate (Paul.txt: 100 bytes squeezed into 10)
    @Test func entriesListEveryFile() throws {
        #expect(try ZipExtractor.entries(in: ZipFixtures.threeFiles) == [
            ZipExtractor.Entry(name: "readme.txt", method: 0,
                               compressedSize: 11, uncompressedSize: 11, localHeaderOffset: 0),
            ZipExtractor.Entry(name: "voices/", method: 0,
                               compressedSize: 0, uncompressedSize: 0, localHeaderOffset: 51),
            ZipExtractor.Entry(name: "voices/Paul.txt", method: 8,
                               compressedSize: 10, uncompressedSize: 100, localHeaderOffset: 88)
        ])
        #expect(try ZipExtractor.entries(in: ZipFixtures.empty).isEmpty)
    }

    /// Every entry starts with "PK", 1, 2 (0x02014B50); anything else means the zip is damaged
    @Test func entryWithoutSignatureThrows() {
        var damaged = ZipFixtures.threeFiles
        damaged[143] = 0x00  // first byte of the first entry's signature

        #expect(throws: ZipExtractorError.badEntry) {
            try ZipExtractor.entries(in: damaged)
        }
    }

    // MARK: Safe Destination Paths (Step 5d)

    /// The space matches the real target folder ("Application Support"); built the same way
    /// as `AppDirectories` folders (`directoryHint: .isDirectory`). Nothing is written to disk
    private let root = URL(filePath: "/tmp/Listen Model", directoryHint: .isDirectory)

    private func destinationPath(for name: String) throws -> String {
        try ZipExtractor.destination(for: name, in: root).path(percentEncoded: false)
    }

    /// Entry names become paths inside the root folder; ".." that stays inside is allowed
    @Test func destinationIsInsideRoot() throws {
        #expect(try destinationPath(for: "readme.txt") == "/tmp/Listen Model/readme.txt")
        #expect(try destinationPath(for: "voices/Paul.txt") == "/tmp/Listen Model/voices/Paul.txt")
        #expect(try destinationPath(for: "voices/../readme.txt") == "/tmp/Listen Model/readme.txt")
    }

    /// Names that climb out of the root folder are refused before anything is written.
    /// "../Listen Model2/x" lands in /tmp/Listen Model2, a different folder whose path
    /// still starts with the text "/tmp/Listen Model"
    @Test func destinationOutsideRootThrows() {
        for name in ["../evil.txt", "voices/../../evil.txt", "..", "../Listen Model2/x"] {
            #expect(throws: ZipExtractorError.unsafePath, "\(name)") {
                try destinationPath(for: name)
            }
        }
    }

    /// The zip format forbids names starting with "/"; refuse them instead of guessing
    @Test func absoluteNameThrows() {
        #expect(throws: ZipExtractorError.unsafePath) {
            try destinationPath(for: "/etc/passwd")
        }
    }

    // MARK: Reading a File's Bytes (Step 5e-1)

    /// readme.txt's local header is at byte 0; its 11 stored bytes follow the header and name
    @Test func contentsOfStoredEntry() throws {
        let data = ZipFixtures.threeFiles
        let readme = try ZipExtractor.entries(in: data)[0]

        #expect(try ZipExtractor.contents(of: readme, in: data) == Data("Hello, zip.".utf8))
    }

    /// The local header's extra field is 4 bytes longer than the file list's,
    /// so the data starts at byte 48, not 44
    @Test func contentsSkipsLocalExtraField() throws {
        let data = ZipFixtures.localExtraField
        let entry = try ZipExtractor.entries(in: data)[0]

        #expect(try ZipExtractor.contents(of: entry, in: data) == Data("Alpha".utf8))
    }

    /// Every local header starts with "PK", 3, 4 (0x04034B50); anything else means the zip is damaged
    @Test func localHeaderWithoutSignatureThrows() throws {
        var damaged = ZipFixtures.threeFiles
        let readme = try ZipExtractor.entries(in: damaged)[0]
        damaged[0] = 0x00  // first byte of readme.txt's local header signature

        #expect(throws: ZipExtractorError.badEntry) {
            try ZipExtractor.contents(of: readme, in: damaged)
        }
    }

    // MARK: Decompressing (Step 5e-2)

    /// Method 0 bytes come back as-is; method 8 (deflate) bytes are decompressed:
    /// Paul.txt's 10 stored bytes become "Paul " x 20 (100 bytes)
    @Test func uncompressedContentsHandlesStoredAndDeflate() throws {
        let data = ZipFixtures.threeFiles
        let entries = try ZipExtractor.entries(in: data)

        #expect(try ZipExtractor.uncompressedContents(of: entries[0], in: data) == Data("Hello, zip.".utf8))
        #expect(try ZipExtractor.uncompressedContents(of: entries[2], in: data)
                == Data(String(repeating: "Paul ", count: 20).utf8))
    }

    /// Any method other than 0 or 8 (12 is bzip2) is refused
    @Test func unsupportedMethodThrows() {
        let bzip2Readme = ZipExtractor.Entry(name: "readme.txt", method: 12,
                                             compressedSize: 11, uncompressedSize: 11, localHeaderOffset: 0)

        #expect(throws: ZipExtractorError.unsupportedMethod) {
            try ZipExtractor.uncompressedContents(of: bzip2Readme, in: ZipFixtures.threeFiles)
        }
    }

    /// The result must be exactly `uncompressedSize` bytes; these entries claim 12 and 99
    /// but really hold 11 and 100
    @Test func wrongUncompressedSizeThrows() {
        let readme = ZipExtractor.Entry(name: "readme.txt", method: 0,
                                        compressedSize: 11, uncompressedSize: 12, localHeaderOffset: 0)
        let paul = ZipExtractor.Entry(name: "voices/Paul.txt", method: 8,
                                      compressedSize: 10, uncompressedSize: 99, localHeaderOffset: 88)

        #expect(throws: ZipExtractorError.sizeMismatch) {
            try ZipExtractor.uncompressedContents(of: readme, in: ZipFixtures.threeFiles)
        }
        #expect(throws: ZipExtractorError.sizeMismatch) {
            try ZipExtractor.uncompressedContents(of: paul, in: ZipFixtures.threeFiles)
        }
    }

    // MARK: Extracting to Disk (Step 5e-3)

    /// Writes `zip` to <temp>/archive.zip, extracts it to <temp>/Listen Model/, runs `check`
    /// with both folders, then deletes <temp>. The extraction folder does not exist beforehand
    private func withExtraction(of zip: Data,
                                _ check: (_ root: URL, _ temp: URL, _ extraction: () throws -> Void) throws -> Void) throws {
        let fileManager = FileManager.default
        let temp = fileManager.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try fileManager.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: temp) }

        let zipURL = temp.appending(path: "archive.zip")
        try zip.write(to: zipURL)
        let root = temp.appending(path: "Listen Model", directoryHint: .isDirectory)

        try check(root, temp) { try ZipExtractor.extract(zipAt: zipURL, to: root) }
    }

    private func fileExists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }

    /// Every file is written with its uncompressed bytes; "voices/" becomes a folder
    @Test func extractWritesFilesAndFolders() throws {
        try withExtraction(of: ZipFixtures.threeFiles) { root, _, extraction in
            try extraction()

            #expect(try Data(contentsOf: root.appending(path: "readme.txt")) == Data("Hello, zip.".utf8))
            #expect(try Data(contentsOf: root.appending(path: "voices/Paul.txt"))
                    == Data(String(repeating: "Paul ", count: 20).utf8))

            var isFolder: ObjCBool = false
            let voicesPath = root.appending(path: "voices", directoryHint: .isDirectory).path(percentEncoded: false)
            #expect(FileManager.default.fileExists(atPath: voicesPath, isDirectory: &isFolder))
            #expect(isFolder.boolValue)
        }
    }

    /// The zip lists only deep/nested/file.txt, with no folder entries;
    /// the folders it needs are created anyway
    @Test func extractCreatesMissingFolders() throws {
        try withExtraction(of: ZipFixtures.nestedWithoutFolders) { root, _, extraction in
            try extraction()

            #expect(try Data(contentsOf: root.appending(path: "deep/nested/file.txt")) == Data("Deep".utf8))
        }
    }

    /// "../evil.txt" is the second entry, but nothing is written at all: not "good.txt"
    /// (entry 1) and not "evil.txt" one folder above the extraction folder
    @Test func unsafeNameWritesNothing() throws {
        try withExtraction(of: ZipFixtures.unsafeName) { root, temp, extraction in
            #expect(throws: ZipExtractorError.unsafePath) {
                try extraction()
            }

            #expect(!fileExists(root.appending(path: "good.txt")))
            #expect(!fileExists(temp.appending(path: "evil.txt")))
        }
    }
}
