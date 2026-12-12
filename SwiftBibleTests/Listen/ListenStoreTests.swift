//
//  ListenStoreTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-11.
//

import Testing
@testable import SwiftBible

/// `ListenStore` with a fake engine and a fake output: no model, no audio hardware
@MainActor
struct ListenStoreTests {

    /// A heading (no verse) then Genesis 1:1. The fake engine makes 100 samples per character:
    /// 12 characters is 1,200 samples (one chunk); 54 characters is 5,400 (1,920 + 1,920 + 1,560)
    private let title = ListenSegment(verseRange: nil, text: "The Creation")
    private let verse1 = ListenSegment(verseRange: RenderedVerseRange(startVerse: 1),
                                       text: "In the beginning God created the heaven and the earth.")

    // MARK: Step 10a

    /// Nothing plays until `play(segments:)` is called
    @Test func startsIdle() {
        let store = ListenStore(engine: FakeSpeechEngine(), output: FakeListenAudioOutput())

        #expect(store.state == .idle)
    }

    // MARK: Step 10b

    /// Each segment is spoken in order and every chunk is scheduled as it arrives
    @Test func playSchedulesSegmentsInOrder() async {
        let engine = FakeSpeechEngine()
        let output = FakeListenAudioOutput()
        let store = ListenStore(engine: engine, output: output)

        store.play(segments: [title, verse1])
        #expect(store.state == .playing)
        await store.playbackTask?.value

        #expect(output.isStarted)
        #expect(engine.spokenTexts == ["The Creation", "In the beginning God created the heaven and the earth."])
        #expect(output.scheduledSampleCounts == [1_200, 1_920, 1_920, 1_560])
    }

    /// Each segment starts where the previous one's audio ended, so step 12 can find the verse
    /// being played from the played position
    @Test func playRecordsTimeline() async {
        let store = ListenStore(engine: FakeSpeechEngine(), output: FakeListenAudioOutput())

        store.play(segments: [title, verse1])
        await store.playbackTask?.value

        #expect(store.timeline.segmentStarts == [
            ListenTimeline.SegmentStart(segment: title, startSample: 0),
            ListenTimeline.SegmentStart(segment: verse1, startSample: 1_200)
        ])
        #expect(store.timeline.totalSampleCount == 6_600)
    }

    // MARK: Step 10c

    /// After the passage is synthesized, stop drops the scheduled audio and the timeline, and stops
    /// the output (the fake clears what it recorded, like the real one)
    @Test func stopReturnsToIdle() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(engine: FakeSpeechEngine(), output: output)
        store.play(segments: [title, verse1])
        await store.playbackTask?.value

        store.stop()

        #expect(store.state == .idle)
        #expect(!output.isStarted)
        #expect(output.scheduledSampleCounts.isEmpty)
        #expect(store.timeline.segmentStarts.isEmpty)
    }

    /// Stop before the task has run: cancelling the task alone doesn't end the stream loop, so
    /// without a cancellation check the task would schedule the whole passage after stop
    @Test func stopRightAfterPlaySchedulesNothing() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(engine: FakeSpeechEngine(), output: output)

        store.play(segments: [title, verse1])
        store.stop()
        await store.playbackTask?.value

        #expect(output.scheduledSampleCounts.isEmpty)
        #expect(store.timeline.totalSampleCount == 0)
    }

    /// Stop while the title's only chunk is being scheduled. That stream then has nothing left,
    /// so the loop ends normally; the title must not be added to the new, empty timeline
    @Test func stopAfterLastChunkAddsNoTimeline() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(engine: FakeSpeechEngine(), output: output)
        output.onSchedule = { count in
            if count == 1 {
                output.onSchedule = nil
                store.stop()
            }
        }

        store.play(segments: [title, verse1])
        await store.playbackTask?.value

        #expect(output.scheduledSampleCounts.isEmpty)
        #expect(store.timeline.segmentStarts.isEmpty)
    }

    /// Stop while Genesis 1:1's first chunk is being scheduled. Its stream still holds two chunks,
    /// and a cancelled task can still receive chunks the stream already holds; none of them may be
    /// scheduled after stop
    @Test func stopMidSegmentSchedulesNothingMore() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(engine: FakeSpeechEngine(), output: output)
        output.onSchedule = { count in
            if count == 2 {
                output.onSchedule = nil
                store.stop()
            }
        }

        store.play(segments: [title, verse1])
        await store.playbackTask?.value

        #expect(output.scheduledSampleCounts.isEmpty)
        #expect(store.timeline.segmentStarts.isEmpty)
    }

    // MARK: Step 10d

    /// Pause and resume only toggle the output; scheduled audio and the timeline stay as they were
    @Test func pauseThenResumeContinues() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(engine: FakeSpeechEngine(), output: output)
        store.play(segments: [title, verse1])
        await store.playbackTask?.value

        store.pause()
        #expect(store.state == .paused)
        #expect(output.isPaused)

        store.resume()
        #expect(store.state == .playing)
        #expect(!output.isPaused)
        #expect(output.scheduledSampleCounts == [1_200, 1_920, 1_920, 1_560])
        #expect(store.timeline.totalSampleCount == 6_600)
    }

    /// Step 17 pauses whenever the app leaves the foreground, even when nothing is playing;
    /// that must not turn idle into paused
    @Test func pauseWhileIdleDoesNothing() {
        let output = FakeListenAudioOutput()
        let store = ListenStore(engine: FakeSpeechEngine(), output: output)

        store.pause()

        #expect(store.state == .idle)
        #expect(!output.isPaused)
    }

    // MARK: Step 11a

    /// Playing another passage (or the same one from the start) replaces the first: the first
    /// task is cancelled before it speaks anything, and only the second passage is scheduled
    @Test func newerPlayReplacesOlder() async {
        let engine = FakeSpeechEngine()
        let output = FakeListenAudioOutput()
        let store = ListenStore(engine: engine, output: output)

        store.play(segments: [title, verse1])
        let firstTask = store.playbackTask
        store.play(segments: [verse1])
        await firstTask?.value
        await store.playbackTask?.value

        #expect(store.state == .playing)
        #expect(engine.spokenTexts == [verse1.text])
        #expect(output.scheduledSampleCounts == [1_920, 1_920, 1_560])
        #expect(store.timeline.segmentStarts == [ListenTimeline.SegmentStart(segment: verse1, startSample: 0)])
    }

    /// The second play arrives while the first passage is mid-way through Genesis 1:1; nothing
    /// from the first passage is left in the output or the timeline
    @Test func newerPlayMidSegmentReplacesOlder() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(engine: FakeSpeechEngine(), output: output)
        output.onSchedule = { count in
            if count == 2 {
                output.onSchedule = nil
                store.play(segments: [title])
            }
        }

        store.play(segments: [title, verse1])
        let firstTask = store.playbackTask
        await firstTask?.value
        // By now the second play has replaced `playbackTask`
        await store.playbackTask?.value

        #expect(output.scheduledSampleCounts == [1_200])
        #expect(store.timeline.segmentStarts == [ListenTimeline.SegmentStart(segment: title, startSample: 0)])
    }

    // MARK: Step 11b

    /// 7,200 characters is 720,000 samples from the fake engine: exactly the 30 s look-ahead
    private let longVerse = ListenSegment(verseRange: RenderedVerseRange(startVerse: 1),
                                          text: String(repeating: "a", count: 7_200))

    /// Polls `condition` every millisecond for up to 2 s (the store's task runs on its own time)
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<2_000 where !condition() {
            try await Task.sleep(for: .milliseconds(1))
        }
        try #require(condition())
    }

    /// With 30 s queued and nothing played, the next segment waits; once 1 s has played, it goes
    @Test(.timeLimit(.minutes(1))) func synthesisWaitsWhileThirtySecondsQueued() async throws {
        let engine = FakeSpeechEngine()
        let output = FakeListenAudioOutput()
        let store = ListenStore(engine: engine, output: output, pollInterval: .milliseconds(5))

        store.play(segments: [longVerse, verse1])
        try await waitUntil { store.timeline.totalSampleCount == 720_000 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(engine.spokenTexts.count == 1)

        output.playedSampleTime = 24_000
        await store.playbackTask?.value

        #expect(engine.spokenTexts.count == 2)
        #expect(store.timeline.totalSampleCount == 725_400)
    }

    /// Stop while waiting ends the task (the time limit fails the test if it never ends)
    @Test(.timeLimit(.minutes(1))) func stopWhileWaitingEndsTask() async throws {
        let engine = FakeSpeechEngine()
        let store = ListenStore(engine: engine, output: FakeListenAudioOutput(),
                                pollInterval: .milliseconds(5))

        store.play(segments: [longVerse, verse1])
        try await waitUntil { store.timeline.totalSampleCount == 720_000 }
        store.stop()
        await store.playbackTask?.value

        #expect(engine.spokenTexts.count == 1)
        #expect(store.timeline.segmentStarts.isEmpty)
    }
}
