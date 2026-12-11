//
//  ListenAudioOutputTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-09.
//

import AVFoundation
import Testing
@testable import SwiftBible

/// Only the pure parts are unit tested; playing audio is a device check (step 22)
@MainActor
struct ListenAudioOutputTests {

    // MARK: Step 9b

    /// Phonon speaks mono Float32 at 24,000 samples per second
    @Test func formatMatchesPhonon() {
        let format = ListenAudioOutput.format

        #expect(format.sampleRate == 24_000)
        #expect(format.channelCount == 1)
        #expect(format.commonFormat == .pcmFormatFloat32)
    }

    /// 3 samples in, a 3-frame buffer out, with the same values in channel 0
    @Test func bufferCopiesSamples() throws {
        let samples: [Float] = [0.25, -0.5, 1]

        let buffer = try #require(ListenAudioOutput.buffer(from: samples))
        let channel = try #require(buffer.floatChannelData?[0])

        #expect(buffer.format == ListenAudioOutput.format)
        #expect(buffer.frameLength == 3)
        #expect((0..<3).map { channel[$0] } == samples)
    }

    /// Nothing to play, so nothing to schedule
    @Test func emptySamplesGiveNoBuffer() {
        #expect(ListenAudioOutput.buffer(from: []) == nil)
    }
}
