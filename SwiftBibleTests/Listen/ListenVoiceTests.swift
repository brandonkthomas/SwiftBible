//
//  ListenVoiceTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-07.
//

import Foundation
import Testing
@testable import SwiftBible

/// Hosted tests: `Bundle.main` is the app, so these check the files that actually ship
struct ListenVoiceTests {

    // MARK: Step 7

    /// Phonon names a voice after its file ("Martha.safetensors" -> "Martha"), so each raw value
    /// must match a file name exactly. The order is the picker's order, default voice first
    @Test func voiceNames() {
        #expect(ListenVoice.allCases.map(\.rawValue) == ["Martha", "Paul", "Sophie", "Heath"])
    }

    /// Every listed voice ships in the app bundle (synced folders copy resources flat into the
    /// bundle root, like `PatrickHand-Regular.ttf`)
    @Test(arguments: ListenVoice.allCases)
    func voiceIsBundled(_ voice: ListenVoice) throws {
        let url = try #require(voice.fileURL)

        #expect(url.lastPathComponent == "\(voice.rawValue).safetensors")
        #expect(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))
    }

    /// Gradium Studio's download holds a `speaker_wavs` tensor; the iOS runtime reads only the
    /// converted `emb` tensor ("voice ... has no `emb` tensor"). A safetensors file starts with an
    /// 8-byte little-endian header length (the upper 4 bytes are 0 for these files), then a JSON
    /// header naming each tensor
    @Test(arguments: ListenVoice.allCases)
    func voiceIsConverted(_ voice: ListenVoice) throws {
        let data = try Data(contentsOf: try #require(voice.fileURL))
        let headerLength = Int(try data.uint32(at: 0))
        let header = try data.string(at: 8, length: headerLength)

        #expect(header.contains("\"emb\""))
        #expect(!header.contains("speaker_wavs"))
    }
}
