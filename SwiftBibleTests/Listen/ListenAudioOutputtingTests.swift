//
//  ListenAudioOutputtingTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-09.
//

import Testing
@testable import SwiftBible

/// The protocol has no behavior of its own. These tests use it only through
/// `any ListenAudioOutputting`, so they compile only when its shape matches what `ListenStore`
/// (steps 10-15) will call
@MainActor
struct ListenAudioOutputtingTests {

    // MARK: Step 9a

    /// Two 80 ms chunks (1,920 samples each at 24,000 per second) and a shorter last chunk
    @Test func scheduleAfterStart() async throws {
        let fake = FakeListenAudioOutput()
        let output: any ListenAudioOutputting = fake

        try await output.start()
        output.schedule([Float](repeating: 0, count: 1_920))
        output.schedule([Float](repeating: 0, count: 1_920))
        output.schedule([Float](repeating: 0, count: 1_560))

        #expect(fake.isStarted)
        #expect(fake.scheduledSampleCounts == [1_920, 1_920, 1_560])
    }

    /// `rate` is settable through a `let` constant, which only works when the protocol is
    /// limited to classes. 48,000 played samples at 24,000 per second is 2 s of source audio
    @Test func rateAndPlayedSampleTime() throws {
        let fake = FakeListenAudioOutput()
        let output: any ListenAudioOutputting = fake

        output.rate = 1.5
        fake.playedSampleCount = 48_000

        #expect(fake.rate == 1.5)
        #expect(output.playedSampleCount == 48_000)
    }

    /// Pause keeps the played position (the verse outline stays put); stop resets it
    @Test func pauseKeepsPositionStopResets() async throws {
        let fake = FakeListenAudioOutput()
        let output: any ListenAudioOutputting = fake
        try await output.start()
        fake.playedSampleCount = 24_000

        output.pause()
        #expect(output.playedSampleCount == 24_000)

        try output.resume()
        output.stop()
        #expect(output.playedSampleCount == 0)
        #expect(!fake.isStarted)
    }
}
