//
//  FakeListenAudioOutput.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-09.
//

@testable import SwiftBible

/// Stands in for `ListenAudioOutput` in `ListenStore` tests; no audio hardware.
/// Records what was scheduled; tests move `playedSampleCount` by hand to simulate playback
@MainActor
final class FakeListenAudioOutput: ListenAudioOutputting {
    var rate: Float = 1
    var playedSampleCount = 0

    private(set) var isStarted = false
    private(set) var isPaused = false

    /// Sample count of each `schedule(_:)` call since the last `start()`, in order
    private(set) var scheduledSampleCounts: [Int] = []

    /// Called after each `schedule(_:)` is recorded, with the number of calls so far; lets a test
    /// act at an exact point during synthesis
    var onSchedule: ((Int) -> Void)?

    /// Set by `ListenStore`; the real output calls it when the system pauses audio
    var onSystemPause: (() -> Void)?

    /// What the real output does for a phone call, Siri, or headphones unplugged
    func simulateSystemPause() {
        onSystemPause?()
    }

    /// Set by `ListenStore`; real output calls this when engine stops itself
    var onEngineStopped: (() -> Void)?

    /// What the real output does when connecting headphones stops the engine
    func simulateEngineStopped() {
        playedSampleCount = 0
        onEngineStopped?()
    }

    func start() throws {
        isStarted = true
        isPaused = false
    }

    func schedule(_ samples: [Float]) {
        scheduledSampleCounts.append(samples.count)
        onSchedule?(scheduledSampleCounts.count)
    }

    func pause() {
        isPaused = true
    }

    func resume() throws {
        isPaused = false
    }

    /// Like the real output: scheduled audio is dropped and the played position goes back to 0
    func stop() {
        isStarted = false
        isPaused = false
        scheduledSampleCounts = []
        playedSampleCount = 0
    }
}
