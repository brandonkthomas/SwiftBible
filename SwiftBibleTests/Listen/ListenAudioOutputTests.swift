//
//  ListenAudioOutputTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-09.
//

import AVFoundation
import Testing
@testable import SwiftBible

/// Only the pure parts are unit tested; playing audio is a device check
@MainActor
struct ListenAudioOutputTests {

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

    /// The speed slider's range: half speed to double speed
    @Test func rateRange() {
        #expect(ListenAudioOutput.rateRange == 0.5...2.0)
    }

    /// Starts at normal speed; values inside the range are kept, values outside are pulled to the
    /// nearest end. No graph exists yet, so no audio hardware is needed
    @Test func rateIsClamped() {
        let output = ListenAudioOutput()
        #expect(output.rate == 1)

        output.rate = 1.5
        #expect(output.rate == 1.5)

        output.rate = 3
        #expect(output.rate == 2)

        output.rate = 0.1
        #expect(output.rate == 0.5)
    }

    /// Nothing has played yet: the engine isn't running, so there is no render time to read
    @Test func playedSampleCountStartsAtZero() {
        #expect(ListenAudioOutput().playedSampleCount == 0)
    }

    /// `ListenStore` holds the real output as `any ListenAudioOutputting`
    @Test func conformsToListenAudioOutputting() {
        let output: any ListenAudioOutputting = ListenAudioOutput()

        output.rate = 1.5

        #expect(output.rate == 1.5)
        #expect(output.playedSampleCount == 0)
    }

    /// A call or Siri starting (interruption began) reports a system pause; the interruption
    /// ending doesn't (the user resumes with Play)
    @Test func interruptionBeganReportsSystemPause() {
        let output = ListenAudioOutput()
        var systemPauseCount = 0
        output.onSystemPause = { systemPauseCount += 1 }

        postSessionNotification(AVAudioSession.interruptionNotification,
                                userInfo: [AVAudioSessionInterruptionTypeKey:
                                            AVAudioSession.InterruptionType.began.rawValue])
        #expect(systemPauseCount == 1)

        postSessionNotification(AVAudioSession.interruptionNotification,
                                userInfo: [AVAudioSessionInterruptionTypeKey:
                                            AVAudioSession.InterruptionType.ended.rawValue])
        #expect(systemPauseCount == 1)
    }

    /// Headphones unplugged (the old route went away) reports a system pause; plugging them in
    /// doesn't
    @Test func headphonesUnpluggedReportsSystemPause() {
        let output = ListenAudioOutput()
        var systemPauseCount = 0
        output.onSystemPause = { systemPauseCount += 1 }

        postSessionNotification(AVAudioSession.routeChangeNotification,
                                userInfo: [AVAudioSessionRouteChangeReasonKey:
                                            AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue])
        #expect(systemPauseCount == 1)

        postSessionNotification(AVAudioSession.routeChangeNotification,
                                userInfo: [AVAudioSessionRouteChangeReasonKey:
                                            AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue])
        #expect(systemPauseCount == 1)
    }

    /// report comes after `post` returns Until then the old engine is still waiting on the
    /// notification, and replacing it there can deadlock
    @Test func engineConfigurationChangeReportsEngineStopped() async throws {
        let output = ListenAudioOutput()
        var engineStoppedCount = 0
        output.onEngineStopped = { engineStoppedCount += 1 }

        NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: nil)
        #expect(engineStoppedCount == 0)

        for _ in 0..<2_000 where engineStoppedCount == 0 {
            try await Task.sleep(for: .milliseconds(1))
        }
        #expect(engineStoppedCount == 1)
    }

    /// NotificationCenter holds the observer blocks; they must not keep the output alive
    @Test func observersDoNotKeepOutputAlive() {
        weak var weakOutput: ListenAudioOutput?

        do {
            let output = ListenAudioOutput()
            weakOutput = output
        }

        #expect(weakOutput == nil)
    }

    // MARK: Private Helpers

    /// Posts what `AVAudioSession` sends. The test runs on the main queue, so observers added with
    /// `queue: .main` run before `post` returns
    private func postSessionNotification(_ name: Notification.Name, userInfo: [AnyHashable: Any]) {
        NotificationCenter.default.post(name: name, object: AVAudioSession.sharedInstance(), userInfo: userInfo)
    }
}
