//
//  ZipFixtures.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-11-26.
//

import Foundation

/// Small zip files for `ZipExtractorTests`, made with Python's `zipfile` and stored as base64
/// (all dates 2026-11-26 00:00, so the bytes never change when regenerated).
enum ZipFixtures {

    /// 335 bytes, 3 entries:
    /// - `readme.txt`: "Hello, zip." (11 bytes, stored as-is)
    /// - `voices/`: a folder
    /// - `voices/Paul.txt`: "Paul " repeated 20 times (100 bytes, deflate-compressed to 10)
    ///
    /// The file list starts at byte 143; the 22-byte end record starts at byte 313.
    static let threeFiles = Data(base64Encoded: """
        UEsDBBQAAAAAAAAAel0dU+1xCwAAAAsAAAAKAAAAcmVhZG1lLnR4dEhlbGxvLCB6aXAuUEsDBBQAAAAAAAAAel0AAAAA\
        AAAAAAAAAAAHAAAAdm9pY2VzL1BLAwQUAAAACAAAAHpd5eCxTQoAAABkAAAADwAAAHZvaWNlcy9QYXVsLnR4dAtILM1R\
        CKAtAQBQSwECFAMUAAAAAAAAAHpdHVPtcQsAAAALAAAACgAAAAAAAAAAAAAAgAEAAAAAcmVhZG1lLnR4dFBLAQIUAxQA\
        AAAAAAAAel0AAAAAAAAAAAAAAAAHAAAAAAAAAAAAAACAATMAAAB2b2ljZXMvUEsBAhQDFAAAAAgAAAB6XeXgsU0KAAAA\
        ZAAAAA8AAAAAAAAAAAAAAIABWAAAAHZvaWNlcy9QYXVsLnR4dFBLBQYAAAAAAwADAKoAAACPAAAAAAA=
        """)!

    /// 152 bytes, 1 entry (`readme.txt`), followed by a 23-byte comment
    /// ("SwiftBible test fixture") after the end record, so the record is not the last 22 bytes.
    ///
    /// The file list starts at byte 51; the end record starts at byte 107.
    static let withComment = Data(base64Encoded: """
        UEsDBBQAAAAAAAAAel0dU+1xCwAAAAsAAAAKAAAAcmVhZG1lLnR4dEhlbGxvLCB6aXAuUEsBAhQDFAAAAAAAAAB6XR1T\
        7XELAAAACwAAAAoAAAAAAAAAAAAAAIABAAAAAHJlYWRtZS50eHRQSwUGAAAAAAEAAQA4AAAAMwAAABcAU3dpZnRCaWJs\
        ZSB0ZXN0IGZpeHR1cmU=
        """)!

    /// 135 bytes, 1 entry: `a.txt`, "Alpha" (5 bytes, stored). Built by hand like zips from
    /// macOS/Linux `zip`: the timestamp extra field is 13 bytes in the local header but 9 bytes in
    /// the file list, so the file's data starts at byte 48 (30 + 5 + 13), not 44 (30 + 5 + 9).
    static let localExtraField = Data(base64Encoded: """
        UEsDBBQAAAAAAAAAel1uFiERBQAAAAUAAAAFAA0AYS50eHRVVAkAAwAAAAAAAAAAQWxwaGFQSwECFAAUAAAAAAAAAHpd\
        bhYhEQUAAAAFAAAABQAJAAAAAAAAAAAAAAAAAAAAYS50eHRVVAUAAwAAAABQSwUGAAAAAAEAAQA8AAAANQAAAAAA
        """)!

    /// 142 bytes, 1 entry: `deep/nested/file.txt`, "Deep" (stored). The zip has no entries for
    /// the `deep/` or `deep/nested/` folders, which is common in real zips.
    static let nestedWithoutFolders = Data(base64Encoded: """
        UEsDBBQAAAAAAAAAel1j96EzBAAAAAQAAAAUAAAAZGVlcC9uZXN0ZWQvZmlsZS50eHREZWVwUEsBAhQDFAAAAAAAAAB6\
        XWP3oTMEAAAABAAAABQAAAAAAAAAAAAAAIABAAAAAGRlZXAvbmVzdGVkL2ZpbGUudHh0UEsFBgAAAAABAAEAQgAAADYA\
        AAAAAA==
        """)!

    /// 220 bytes, 2 entries, both stored: `good.txt` ("Good"), then `../evil.txt` ("Evil"),
    /// which would land one folder above the extraction folder.
    static let unsafeName = Data(base64Encoded: """
        UEsDBBQAAAAAAAAAel2s4bbMBAAAAAQAAAAIAAAAZ29vZC50eHRHb29kUEsDBBQAAAAAAAAAel1snsktBAAAAAQAAAAL\
        AAAALi4vZXZpbC50eHRFdmlsUEsBAhQDFAAAAAAAAAB6XazhtswEAAAABAAAAAgAAAAAAAAAAAAAAIABAAAAAGdvb2Qu\
        dHh0UEsBAhQDFAAAAAAAAAB6XWyeyS0EAAAABAAAAAsAAAAAAAAAAAAAAIABKgAAAC4uL2V2aWwudHh0UEsFBgAAAAAC\
        AAIAbwAAAFcAAAAAAA==
        """)!

    /// 624 bytes: a tiny stand-in for the Phonon model archive, laid out like the real
    /// `phonon-31m-en-coreml.zip` (one top folder, `phonon-31m-en/`), all deflate:
    /// - `phonon-31m-en/bundle.json`: `{"built":1,"files":[...]}` listing the two files below
    ///   with their sizes and SHA-256, as `PhononModels` expects
    /// - `phonon-31m-en/model.bin`: "model"
    /// - `phonon-31m-en/voices/Default.safetensors`: "default"
    static let modelBundle = Data(base64Encoded: """
        UEsDBBQAAAAIAAAAel0KYo1ttgAAAPoAAAAZAAAAcGhvbm9uLTMxbS1lbi9idW5kbGUuanNvbk3OO27DMBBF0b1MLTjk\
        8K86uwhSDOcDC1CswJRTxNDeo8pI94BXnPuE/ljWHWY/gS2rDpg/nvBN+xVm+NpE10tfbjDBWH4V5nSOK2HK59tCQY7F\
        qZJIUpbGgUtk7IF7DsGqoqGRlNYwOXJWnOSEPfeKSSMc00v62RbW8fauRo91vwwy3fU2tvt40eUfHQpVVfasvuVaxAc0\
        xeaSF6aMTXyOesa1VDv56CVZ9CHQGeVyrQbH5/EHUEsDBBQAAAAIAAAAel3ZcpXXBwAAAAUAAAAXAAAAcGhvbm9uLTMx\
        bS1lbi9tb2RlbC5iaW7LzU9JzQEAUEsDBBQAAAAIAAAAel3fAF7jCQAAAAcAAAAoAAAAcGhvbm9uLTMxbS1lbi92b2lj\
        ZXMvRGVmYXVsdC5zYWZldGVuc29yc0tJTUsszSkBAFBLAQIUAxQAAAAIAAAAel0KYo1ttgAAAPoAAAAZAAAAAAAAAAAA\
        AACAAQAAAABwaG9ub24tMzFtLWVuL2J1bmRsZS5qc29uUEsBAhQDFAAAAAgAAAB6XdlyldcHAAAABQAAABcAAAAAAAAA\
        AAAAAIAB7QAAAHBob25vbi0zMW0tZW4vbW9kZWwuYmluUEsBAhQDFAAAAAgAAAB6Xd8AXuMJAAAABwAAACgAAAAAAAAA\
        AAAAAIABKQEAAHBob25vbi0zMW0tZW4vdm9pY2VzL0RlZmF1bHQuc2FmZXRlbnNvcnNQSwUGAAAAAAMAAwDiAAAAeAEA\
        AAAA
        """)!

    /// 22 bytes: a zip with no entries is only the end record (0 entries, file list at byte 0).
    static let empty = Data(base64Encoded: "UEsFBgAAAAAAAAAAAAAAAAAAAAAAAA==")!
}
