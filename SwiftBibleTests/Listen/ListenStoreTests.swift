//
//  ListenStoreTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-11.
//

import Foundation
import Testing
@testable import SwiftBible

/// `ListenStore` with a fake engine and a fake output: no model, no audio hardware
@MainActor
struct ListenStoreTests {

    /// A heading (no verse) then Genesis 1:1. The fake engine makes 100 samples per character:
    /// 12 characters is 1,200 samples (one chunk); 54 characters is 5,400 (1,920 + 1,920 + 1,560)
    /// Genesis 1 and 2 in one translation; 2 stands in for any other passage the Reader shows
    private let genesis1 = BiblePassageKey(translationID: 111, bookCode: "GEN", chapter: 1)
    private let genesis2 = BiblePassageKey(translationID: 111, bookCode: "GEN", chapter: 2)

    private let title = ListenSegment(verseRange: nil, text: "The Creation")
    private let verse1 = ListenSegment(verseRange: RenderedVerseRange(startVerse: 1),
                                       text: "In the beginning God created the heaven and the earth.")
    private let verse2 = ListenSegment(verseRange: RenderedVerseRange(startVerse: 2),
                                       text: "And the earth was without form, and void.")

    /// Nothing plays until `play(segments:)` is called
    @Test func startsIdle() {
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(),
                                output: FakeListenAudioOutput())

        #expect(store.state == .idle)
    }

    /// Each segment is spoken in order and every chunk is scheduled as it arrives
    @Test func playSchedulesSegmentsInOrder() async {
        let engine = FakeSpeechEngine()
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(engine: engine), networkStatus: FakeNetworkStatus(),
                                output: output)

        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        #expect(store.state == .playing)
        #expect(output.isStarted)
        #expect(engine.spokenTexts == ["The Creation", "In the beginning God created the heaven and the earth."])
        #expect(output.scheduledSampleCounts == [1_200, 1_920, 1_920, 1_560])
    }

    /// Each segment starts where the previous one's audio ended, so `updatePosition()` can find the verse
    /// being played from the played position
    @Test func playRecordsTimeline() async {
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(),
                                output: FakeListenAudioOutput())

        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        #expect(store.timeline.segmentStarts == [
            ListenTimeline.SegmentStart(segment: title, startSample: 0),
            ListenTimeline.SegmentStart(segment: verse1, startSample: 1_200)
        ])
        #expect(store.timeline.totalSampleCount == 6_600)
    }

    /// After the passage is synthesized, stop drops the scheduled audio and the timeline, and stops
    /// the output (the fake clears what it recorded, like the real one)
    @Test func stopReturnsToIdle() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        store.play(segments: [title, verse1], passage: genesis1)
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
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)

        store.play(segments: [title, verse1], passage: genesis1)
        store.stop()
        await store.playbackTask?.value

        #expect(output.scheduledSampleCounts.isEmpty)
        #expect(store.timeline.totalSampleCount == 0)
    }

    /// Stop while the title's only chunk is being scheduled. That stream then has nothing left,
    /// so the loop ends normally; the title must not be added to the new, empty timeline
    @Test func stopAfterLastChunkAddsNoTimeline() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        output.onSchedule = { count in
            if count == 1 {
                output.onSchedule = nil
                store.stop()
            }
        }

        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        #expect(output.scheduledSampleCounts.isEmpty)
        #expect(store.timeline.segmentStarts.isEmpty)
    }

    /// Stop while Genesis 1:1's first chunk is being scheduled. Its stream still holds two chunks,
    /// and a cancelled task can still receive chunks the stream already holds; none of them may be
    /// scheduled after stop
    @Test func stopMidSegmentSchedulesNothingMore() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        output.onSchedule = { count in
            if count == 2 {
                output.onSchedule = nil
                store.stop()
            }
        }

        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        #expect(output.scheduledSampleCounts.isEmpty)
        #expect(store.timeline.segmentStarts.isEmpty)
    }

    /// Pause and resume only toggle the output; scheduled audio and the timeline stay as they were
    @Test func pauseThenResumeContinues() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        store.play(segments: [title, verse1], passage: genesis1)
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

    /// `ListenModeModifier` pauses whenever the app leaves the foreground, even when nothing is playing;
    /// that must not turn idle into paused
    @Test func pauseWhileIdleDoesNothing() {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)

        store.pause()

        #expect(store.state == .idle)
        #expect(!output.isPaused)
    }

    /// Playing another passage (or the same one from the start) replaces the first: the first
    /// task is cancelled before it speaks anything, and only the second passage is scheduled
    @Test func newerPlayReplacesOlder() async {
        let engine = FakeSpeechEngine()
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(engine: engine), networkStatus: FakeNetworkStatus(),
                                output: output)

        store.play(segments: [title, verse1], passage: genesis1)
        let firstTask = store.playbackTask
        store.play(segments: [verse1], passage: genesis1)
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
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        output.onSchedule = { count in
            if count == 2 {
                output.onSchedule = nil
                store.play(segments: [title], passage: genesis1)
            }
        }

        store.play(segments: [title, verse1], passage: genesis1)
        let firstTask = store.playbackTask
        await firstTask?.value
        // By now the second play has replaced `playbackTask`
        await store.playbackTask?.value

        #expect(output.scheduledSampleCounts == [1_200])
        #expect(store.timeline.segmentStarts == [ListenTimeline.SegmentStart(segment: title, startSample: 0)])
    }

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
        let store = ListenStore(model: FakeListenModel(engine: engine), networkStatus: FakeNetworkStatus(),
                                output: output, pollInterval: .milliseconds(5))

        store.play(segments: [longVerse, verse1], passage: genesis1)
        try await waitUntil { store.timeline.totalSampleCount == 720_000 }
        try await Task.sleep(for: .milliseconds(50))
        #expect(engine.spokenTexts.count == 1)

        output.playedSampleCount = 24_000
        await store.playbackTask?.value

        #expect(engine.spokenTexts.count == 2)
        #expect(store.timeline.totalSampleCount == 725_400)
    }

    /// Stop while waiting ends the task (the time limit fails the test if it never ends)
    @Test(.timeLimit(.minutes(1))) func stopWhileWaitingEndsTask() async throws {
        let engine = FakeSpeechEngine()
        let store = ListenStore(model: FakeListenModel(engine: engine), networkStatus: FakeNetworkStatus(),
                                output: FakeListenAudioOutput(),
                                pollInterval: .milliseconds(5))

        store.play(segments: [longVerse, verse1], passage: genesis1)
        try await waitUntil { store.timeline.totalSampleCount == 720_000 }
        store.stop()
        await store.playbackTask?.value

        #expect(engine.spokenTexts.count == 1)
        #expect(store.timeline.segmentStarts.isEmpty)
    }

    /// Title is samples 0-1,199 (no verse), verse 1 is 1,200-6,599, verse 2 starts at 6,600.
    /// The test moves the fake's played position by hand, then asks the store to read it
    @Test func currentVerseFollowsPlayedPosition() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        store.play(segments: [title, verse1, verse2], passage: genesis1)
        await store.playbackTask?.value

        store.updatePosition()
        #expect(store.currentVerseRange == nil)

        output.playedSampleCount = 1_200
        store.updatePosition()
        #expect(store.currentVerseRange == 1...1)

        output.playedSampleCount = 6_599
        store.updatePosition()
        #expect(store.currentVerseRange == 1...1)

        output.playedSampleCount = 6_600
        store.updatePosition()
        #expect(store.currentVerseRange == 2...2)
    }

    /// A segment covering combined verses ("16-17") outlines the whole range
    @Test func currentVerseRangeCoversCombinedVerses() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        let combined = ListenSegment(verseRange: RenderedVerseRange(startVerse: 16, endVerse: 17),
                                     text: "For God so loved the world.")
        store.play(segments: [combined], passage: genesis1)
        await store.playbackTask?.value

        store.updatePosition()

        #expect(store.currentVerseRange == 16...17)
    }

    /// Nothing is being read after stop, so no verse is outlined
    @Test func stopClearsCurrentVerse() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value
        output.playedSampleCount = 1_200
        store.updatePosition()

        store.stop()

        #expect(store.currentVerseRange == nil)
    }

    /// Everything is synthesized: time left is the unplayed audio, divided by the rate.
    /// Title + Genesis 1:1 is 6,600 samples (0.275 s at 24,000 per second)
    @Test func secondsLeftCountsUnplayedAudio() async throws {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        store.updatePosition()
        #expect(try #require(store.secondsLeft) == 6_600.0 / 24_000)

        output.playedSampleCount = 1_200
        store.updatePosition()
        #expect(try #require(store.secondsLeft) == 5_400.0 / 24_000)

        output.rate = 2
        store.updatePosition()
        #expect(try #require(store.secondsLeft) == 5_400.0 / 24_000 / 2)
    }

    /// Synthesis is waiting at the look-ahead limit, so Genesis 1:1 has no audio yet. Its 54
    /// characters are estimated at the rate measured so far: 30 s for 7,200 characters.
    /// After stop there is nothing left to time
    @Test(.timeLimit(.minutes(1))) func secondsLeftEstimatesUnsynthesizedText() async throws {
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(),
                                output: FakeListenAudioOutput(),
                                pollInterval: .milliseconds(5))
        store.play(segments: [longVerse, verse1], passage: genesis1)
        try await waitUntil { store.timeline.totalSampleCount == 720_000 }

        store.updatePosition()
        let secondsLeft = try #require(store.secondsLeft)
        #expect(abs(secondsLeft - (30 + 54 * (30.0 / 7_200))) < 0.000_001)

        store.stop()
        #expect(store.secondsLeft == nil)
    }

    /// Every segment is synthesized; once the last sample (6,599) has played, playback is finished
    /// and the output is stopped, which releases the audio session for other apps
    @Test func finishesAfterLastSampleIsPlayed() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        output.playedSampleCount = 6_599
        store.updatePosition()
        #expect(store.state == .playing)

        output.playedSampleCount = 6_600
        store.updatePosition()
        #expect(store.state == .finished)
        #expect(!output.isStarted)
        #expect(store.currentVerseRange == nil)
    }

    /// All scheduled audio has played, but Genesis 1:1 is still waiting to be synthesized:
    /// that is a gap, not the end
    @Test(.timeLimit(.minutes(1))) func notFinishedWhileSegmentsRemain() async throws {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output,
                                pollInterval: .milliseconds(5))
        store.play(segments: [longVerse, verse1], passage: genesis1)
        try await waitUntil { store.timeline.totalSampleCount == 720_000 }

        output.playedSampleCount = 720_000
        store.updatePosition()

        #expect(store.state == .playing)
        store.stop()
    }

    /// Nobody calls `updatePosition()` here: the store's own polling task picks up the new
    /// played position
    @Test(.timeLimit(.minutes(1))) func positionUpdatesOnItsOwn() async throws {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output,
                                pollInterval: .milliseconds(5))
        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        output.playedSampleCount = 1_200

        try await waitUntil { store.currentVerseRange == 1...1 }
        store.stop()
    }

    /// Playing past the last sample finishes playback, and the polling task ends with it
    @Test(.timeLimit(.minutes(1))) func pollingEndsWhenFinished() async throws {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output,
                                pollInterval: .milliseconds(5))
        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        output.playedSampleCount = 6_600
        await store.positionTask?.value

        #expect(store.state == .finished)
    }

    /// Stop ends the polling task (the time limit fails the test if it never ends)
    @Test(.timeLimit(.minutes(1))) func stopEndsPolling() async {
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(),
                                output: FakeListenAudioOutput(),
                                pollInterval: .milliseconds(5))
        store.play(segments: [title, verse1], passage: genesis1)
        let positionTask = store.positionTask

        store.stop()
        await positionTask?.value

        #expect(positionTask != nil)
        #expect(store.state == .idle)
    }

    /// Pausing must not end polling: after resume, the verse still follows playback
    @Test(.timeLimit(.minutes(1))) func pollingContinuesAfterPauseAndResume() async throws {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output,
                                pollInterval: .milliseconds(5))
        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        store.pause()
        try await Task.sleep(for: .milliseconds(20))
        store.resume()
        output.playedSampleCount = 1_200

        try await waitUntil { store.currentVerseRange == 1...1 }
        store.stop()
    }

    /// The chosen voice is set on the engine before the first segment is spoken
    @Test func voiceIsSetBeforeSpeaking() async {
        let engine = FakeSpeechEngine()
        let store = ListenStore(model: FakeListenModel(engine: engine), networkStatus: FakeNetworkStatus(),
                                output: FakeListenAudioOutput())

        store.setVoice(.heath)
        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        #expect(engine.spokenVoices == [.heath, .heath])
    }

    /// A different voice while playing stops playback (the next play uses the new voice);
    /// choosing the voice already in use changes nothing
    @Test func changingVoiceWhilePlayingStops() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        store.setVoice(.heath)
        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        store.setVoice(.heath)
        #expect(store.state == .playing)

        store.setVoice(.paul)
        #expect(store.state == .idle)
        #expect(!output.isStarted)
    }

    /// Rate changes apply to the audio immediately, without restarting, and time left follows
    @Test func rateChangesLive() async throws {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        store.setRate(1.5)
        store.updatePosition()

        #expect(output.rate == 1.5)
        #expect(store.state == .playing)
        #expect(try #require(store.secondsLeft) == 6_600.0 / 24_000 / 1.5)
    }

    /// Play prepares first (the model loads inside the playback task), then plays
    @Test func preparesThenPlays() async {
        let model = FakeListenModel()
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: model, networkStatus: FakeNetworkStatus(), output: output)

        store.play(segments: [title, verse1], passage: genesis1)
        #expect(store.state == .preparing)
        #expect(!output.isStarted)
        await store.playbackTask?.value

        #expect(store.state == .playing)
        #expect(output.isStarted)
        #expect(model.loadCount == 1)
    }

    /// The loaded engine is kept: loading again would cost seconds on every Play
    @Test func engineIsLoadedOnce() async {
        let model = FakeListenModel()
        let store = ListenStore(model: model, networkStatus: FakeNetworkStatus(),
                                output: FakeListenAudioOutput())

        store.play(segments: [title], passage: genesis1)
        await store.playbackTask?.value
        store.play(segments: [verse1], passage: genesis1)
        await store.playbackTask?.value

        #expect(model.loadCount == 1)
        #expect(model.engine.spokenTexts == [title.text, verse1.text])
    }

    /// A failed load shows an error and leaves the audio untouched; Play again retries the load
    @Test func loadFailureFailsAndPlayRetries() async {
        let model = FakeListenModel()
        model.loadError = FakeListenModelError()
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: model, networkStatus: FakeNetworkStatus(), output: output)

        store.play(segments: [title], passage: genesis1)
        await store.playbackTask?.value
        #expect(store.state == .failed(.loadFailed))
        #expect(!output.isStarted)

        model.loadError = nil
        store.play(segments: [title], passage: genesis1)
        await store.playbackTask?.value
        #expect(store.state == .playing)
        #expect(model.loadCount == 2)
    }

    /// Not installed: download (progress shown in the state), then load and play.
    /// The next play finds it installed and doesn't download again
    @Test(.timeLimit(.minutes(1))) func notInstalledDownloadsThenPlays() async throws {
        let model = FakeListenModel()
        model.isInstalled = false
        model.holdsInstall = true
        let store = ListenStore(model: model, networkStatus: FakeNetworkStatus(),
                                output: FakeListenAudioOutput())

        store.play(segments: [title], passage: genesis1)
        try await waitUntil { store.state == .downloading(1) }
        model.finishInstall()
        await store.playbackTask?.value

        #expect(store.state == .playing)
        #expect(model.installCount == 1)
        #expect(model.loadCount == 1)

        store.play(segments: [verse1], passage: genesis1)
        await store.playbackTask?.value
        #expect(model.installCount == 1)
    }

    /// A failed download shows an error and loads nothing; Play again retries the download
    @Test func downloadFailureFailsAndPlayRetries() async {
        let model = FakeListenModel()
        model.isInstalled = false
        model.installError = FakeListenModelError()
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: model, networkStatus: FakeNetworkStatus(), output: output)

        store.play(segments: [title], passage: genesis1)
        await store.playbackTask?.value
        #expect(store.state == .failed(.downloadFailed))
        #expect(model.loadCount == 0)
        #expect(!output.isStarted)

        model.installError = nil
        store.play(segments: [title], passage: genesis1)
        await store.playbackTask?.value
        #expect(store.state == .playing)
        #expect(model.installCount == 2)
    }

    /// Offline with no model: fails at once, without trying the download or the load
    @Test func offlineWithoutModelFails() async {
        let model = FakeListenModel()
        model.isInstalled = false
        let networkStatus = FakeNetworkStatus()
        networkStatus.isOnline = false
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: model, networkStatus: networkStatus, output: output)

        store.play(segments: [title], passage: genesis1)
        await store.playbackTask?.value

        #expect(store.state == .failed(.offline))
        #expect(model.installCount == 0)
        #expect(model.loadCount == 0)
        #expect(!output.isStarted)
    }

    /// An installed model plays offline: only the download needs the network
    @Test func offlineWithModelPlays() async {
        let networkStatus = FakeNetworkStatus()
        networkStatus.isOnline = false
        let store = ListenStore(model: FakeListenModel(), networkStatus: networkStatus,
                                output: FakeListenAudioOutput())

        store.play(segments: [title], passage: genesis1)
        await store.playbackTask?.value

        #expect(store.state == .playing)
    }

    /// A download cut off by a lost connection shows offline, not a general download failure
    @Test func connectionLostDuringDownloadFailsOffline() async {
        let model = FakeListenModel()
        model.isInstalled = false
        model.installError = URLError(.networkConnectionLost)
        let store = ListenStore(model: model, networkStatus: FakeNetworkStatus(), output: FakeListenAudioOutput())

        store.play(segments: [title], passage: genesis1)
        await store.playbackTask?.value

        #expect(store.state == .failed(.offline))
    }

    /// Low Data Mode with no model: asks before the download; nothing is downloaded, loaded or started
    @Test func lowDataModeAsksBeforeDownloading() async {
        let model = FakeListenModel()
        model.isInstalled = false
        let networkStatus = FakeNetworkStatus()
        networkStatus.isInLowDataMode = true
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: model, networkStatus: networkStatus, output: output)

        store.play(segments: [title], passage: genesis1)
        await store.playbackTask?.value

        #expect(store.state == .needsConstrainedDownloadConfirmation)
        #expect(model.installCount == 0)
        #expect(model.loadCount == 0)
        #expect(!output.isStarted)
    }

    /// After confirming, the next play downloads without asking again (the sheet's alert calls
    /// `confirmDownload()`, then `play(segments:)`)
    @Test func confirmThenPlayDownloads() async {
        let engine = FakeSpeechEngine()
        let model = FakeListenModel(engine: engine)
        model.isInstalled = false
        let networkStatus = FakeNetworkStatus()
        networkStatus.isInLowDataMode = true
        let store = ListenStore(model: model, networkStatus: networkStatus, output: FakeListenAudioOutput())

        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value
        store.confirmDownload()
        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        #expect(store.state == .playing)
        #expect(model.installCount == 1)
        #expect(engine.spokenTexts == [title.text, verse1.text])
    }

    /// Confirming counts only while asking: confirming while idle, or after Stop declined,
    /// still asks on the next play
    @Test func confirmOnlyCountsWhileAsking() async {
        let model = FakeListenModel()
        model.isInstalled = false
        let networkStatus = FakeNetworkStatus()
        networkStatus.isInLowDataMode = true
        let store = ListenStore(model: model, networkStatus: networkStatus, output: FakeListenAudioOutput())

        store.confirmDownload()
        store.play(segments: [title], passage: genesis1)
        await store.playbackTask?.value
        #expect(store.state == .needsConstrainedDownloadConfirmation)

        store.stop()
        store.confirmDownload()
        store.play(segments: [title], passage: genesis1)
        await store.playbackTask?.value

        #expect(store.state == .needsConstrainedDownloadConfirmation)
        #expect(model.installCount == 0)
    }

    /// Not enough free space with no model: fails without downloading, loading or starting output
    @Test func notEnoughSpaceFails() async {
        let model = FakeListenModel()
        model.isInstalled = false
        model.hasSpaceToInstall = false
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: model, networkStatus: FakeNetworkStatus(), output: output)

        store.play(segments: [title], passage: genesis1)
        await store.playbackTask?.value

        #expect(store.state == .failed(.needsFreeStorageSpace))
        #expect(model.installCount == 0)
        #expect(model.loadCount == 0)
        #expect(!output.isStarted)
    }

    /// Low Data Mode doesn't ask about a download that can't fit
    @Test func notEnoughSpaceFailsBeforeAsking() async {
        let model = FakeListenModel()
        model.isInstalled = false
        model.hasSpaceToInstall = false
        let networkStatus = FakeNetworkStatus()
        networkStatus.isInLowDataMode = true
        let store = ListenStore(model: model, networkStatus: networkStatus, output: FakeListenAudioOutput())

        store.play(segments: [title], passage: genesis1)
        await store.playbackTask?.value

        #expect(store.state == .failed(.needsFreeStorageSpace))
    }

    /// An installed model plays on a full disk: only the download needs the space
    @Test func installedModelIgnoresFreeSpace() async {
        let model = FakeListenModel()
        model.hasSpaceToInstall = false
        let store = ListenStore(model: model, networkStatus: FakeNetworkStatus(), output: FakeListenAudioOutput())

        store.play(segments: [title], passage: genesis1)
        await store.playbackTask?.value

        #expect(store.state == .playing)
    }

    /// Play remembers which passage it is reading; stop forgets it
    @Test func playRemembersPassage() async {
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(),
                                output: FakeListenAudioOutput())

        store.play(segments: [title], passage: genesis1)
        #expect(store.passage == genesis1)

        store.stop()
        #expect(store.passage == nil)
    }

    /// The Reader showing another passage (or another translation) stops playback
    @Test func readerShowingAnotherPassageStops() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        store.readerSelected(genesis2)

        #expect(store.state == .idle)
        #expect(store.passage == nil)
        #expect(!output.isStarted)
    }

    /// The Reader showing the same passage again (a reload) keeps playing; while idle it does nothing
    @Test func readerShowingSamePassageKeepsPlaying() async {
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(),
                                output: FakeListenAudioOutput())

        store.readerSelected(genesis2)
        #expect(store.state == .idle)

        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value
        store.readerSelected(genesis1)

        #expect(store.state == .playing)
        #expect(store.passage == genesis1)
    }

    /// A system pause (phone call, Siri, headphones unplugged) while playing acts like the Pause
    /// button, so Play continues from there
    @Test func systemPauseWhilePlayingPauses() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value

        output.simulateSystemPause()
        #expect(store.state == .paused)
        #expect(output.isPaused)

        store.resume()
        #expect(store.state == .playing)
    }

    /// A system pause only matters while playing
    @Test func systemPauseWhileIdleDoesNothing() {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)

        output.simulateSystemPause()

        #expect(store.state == .idle)
        #expect(!output.isPaused)
    }

    /// Connecting headphones can stop the engine and drop its queued audio, so the rest of the passage
    /// is spoken again from the start of the verse being read
    @Test func restartBeginsAtCurrentSegment() async {
        let engine = FakeSpeechEngine()
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(engine: engine), networkStatus: FakeNetworkStatus(),
                                output: output)
        store.play(segments: [title, verse1, verse2], passage: genesis1)
        await store.playbackTask?.value
        output.playedSampleCount = 3_000
        store.updatePosition()

        store.restartFromCurrentSegment()
        await store.playbackTask?.value

        #expect(store.state == .playing)
        #expect(store.passage == genesis1)
        #expect(engine.spokenTexts == [title.text, verse1.text, verse2.text, verse1.text, verse2.text])
        #expect(store.timeline.segmentStarts.map(\.segment) == [verse1, verse2])
    }

    /// A stopped engine reports 0 samples played. The store may read that before it restarts, and must
    /// still restart at verse 2 rather than at the title
    @Test func restartIgnoresPositionOfStoppedEngine() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        store.play(segments: [title, verse1, verse2], passage: genesis1)
        await store.playbackTask?.value
        output.playedSampleCount = 6_600
        store.updatePosition()
        output.playedSampleCount = 0
        store.updatePosition()

        store.restartFromCurrentSegment()
        await store.playbackTask?.value

        #expect(store.timeline.segmentStarts.map(\.segment) == [verse2])
    }

    /// A new passage starts at its own beginning, not where the last one stopped
    @Test func restartAfterNewPlayBeginsAtFirstSegment() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        store.play(segments: [title, verse1, verse2], passage: genesis1)
        await store.playbackTask?.value
        output.playedSampleCount = 6_600
        store.updatePosition()

        store.play(segments: [verse1, verse2], passage: genesis2)
        await store.playbackTask?.value
        store.restartFromCurrentSegment()
        await store.playbackTask?.value

        #expect(store.passage == genesis2)
        #expect(store.timeline.segmentStarts.map(\.segment) == [verse1, verse2])
    }

    /// Nothing starts on its own when the user isn't listening
    @Test func restartWhilePausedOrIdleDoesNothing() async {
        let engine = FakeSpeechEngine()
        let store = ListenStore(model: FakeListenModel(engine: engine), networkStatus: FakeNetworkStatus(),
                                output: FakeListenAudioOutput())

        store.restartFromCurrentSegment()
        #expect(store.state == .idle)

        store.play(segments: [title, verse1], passage: genesis1)
        await store.playbackTask?.value
        store.pause()
        store.restartFromCurrentSegment()
        await store.playbackTask?.value

        #expect(store.state == .paused)
        #expect(engine.spokenTexts == [title.text, verse1.text])
    }

    /// Connecting headphones stops the engine; the store starts again at the verse being read
    @Test func engineStoppedWhilePlayingRestarts() async {
        let output = FakeListenAudioOutput()
        let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
        store.play(segments: [title, verse1, verse2], passage: genesis1)
        await store.playbackTask?.value
        output.playedSampleCount = 3_000
        store.updatePosition()

        output.simulateEngineStopped()
        await store.playbackTask?.value

        #expect(store.state == .playing)
        #expect(store.timeline.segmentStarts.map(\.segment) == [verse1, verse2])
    }

    /// The output holds the store's callback; that must not keep the store alive
    @Test func outputDoesNotKeepStoreAlive() {
        let output = FakeListenAudioOutput()
        weak var weakStore: ListenStore?

        do {
            let store = ListenStore(model: FakeListenModel(), networkStatus: FakeNetworkStatus(), output: output)
            weakStore = store
        }

        #expect(weakStore == nil)
    }

    /// Auto-Lock pauses Listen, so the screen stays on while audio is playing or on its way.
    /// Downloading counts: a locked phone suspends the app and the download with it
    @Test(arguments: [ListenStore.State.downloading(0.5), .preparing, .playing])
    func keepsScreenAwakeWhileWorking(state: ListenStore.State) {
        #expect(state.keepsScreenAwake)
    }

    /// Nothing is playing or on its way, so the phone may lock as usual
    @Test(arguments: [ListenStore.State.idle, .paused, .finished,
                      .needsConstrainedDownloadConfirmation, .failed(.offline)])
    func allowsAutoLockWhenNotWorking(state: ListenStore.State) {
        #expect(!state.keepsScreenAwake)
    }
}
