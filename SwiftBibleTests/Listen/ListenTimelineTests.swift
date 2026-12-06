//
//  ListenTimelineTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-11-26.
//

import Testing
@testable import SwiftBible

struct ListenTimelineTests {

    private let verse1 = ListenSegment(verseRange: RenderedVerseRange(startVerse: 1), text: "Alpha text.")
    private let verse2 = ListenSegment(verseRange: RenderedVerseRange(startVerse: 2), text: "Beta text.")

    /// Verse 1 is 1 s of audio (24,000 samples at 24 kHz), verse 2 is 2 s
    private func twoVerseTimeline() -> ListenTimeline {
        var timeline = ListenTimeline()
        timeline.append(verse1, sampleCount: 24_000)
        timeline.append(verse2, sampleCount: 48_000)
        return timeline
    }

    /// An empty timeline has no audio; each append adds that verse's samples to the total
    @Test func appendAddsUpSampleCounts() {
        #expect(ListenTimeline().totalSampleCount == 0)
        #expect(twoVerseTimeline().totalSampleCount == 72_000)
    }

    /// Step 3b: each appended verse is remembered with the sample where its audio starts,
    /// which is the total before it was added (verse 1 at 0, verse 2 at 24,000)
    @Test func appendRemembersWhereEachSegmentStarts() {
        #expect(ListenTimeline().segmentStarts.isEmpty)
        #expect(twoVerseTimeline().segmentStarts == [
            ListenTimeline.SegmentStart(segment: verse1, startSample: 0),
            ListenTimeline.SegmentStart(segment: verse2, startSample: 24_000)
        ])
    }

    /// Verses play back to back: verse 1 is samples 0 through 23,999, verse 2 starts at 24,000
    @Test func sampleMapsToPlayingSegment() {
        let timeline = twoVerseTimeline()

        #expect(timeline.segment(atSample: 0) == verse1)
        #expect(timeline.segment(atSample: 23_999) == verse1)
        #expect(timeline.segment(atSample: 30_000) == verse2)
    }

    /// The first sample of a segment belongs to that segment, not the one before it
    @Test func boundarySampleBelongsToNextSegment() {
        let timeline = twoVerseTimeline()

        #expect(timeline.segment(atSample: 24_000) == verse2)
    }

    /// Nothing is playing before the first sample, at or past the end, or in an empty timeline
    @Test func sampleOutsideTimelineIsNil() {
        let timeline = twoVerseTimeline()

        #expect(timeline.segment(atSample: -1) == nil)
        #expect(timeline.segment(atSample: 72_000) == nil)
        #expect(ListenTimeline().segment(atSample: 0) == nil)
    }

    // MARK: Time Left

    /// Step 4a: seconds of audio added but not yet played, at 24,000 samples per second
    /// (72,000 total; 30,000 played leaves 42,000 samples, which is 1.75 s)
    @Test func unplayedSecondsCountsAudioNotYetPlayed() {
        let timeline = twoVerseTimeline()

        #expect(timeline.unplayedSeconds(afterSample: 0) == 3.0)
        #expect(timeline.unplayedSeconds(afterSample: 30_000) == 1.75)
    }

    /// Step 4a: once the player reaches or passes the end, nothing is left (never negative)
    @Test func unplayedSecondsIsZeroAtOrPastEnd() {
        let timeline = twoVerseTimeline()

        #expect(timeline.unplayedSeconds(afterSample: 72_000) == 0)
        #expect(timeline.unplayedSeconds(afterSample: 80_000) == 0)
    }

    /// Step 4b: before any audio exists, the estimate is the default 0.075 s per character
    @Test func secondsPerCharacterDefaultsBeforeAnyAudio() {
        let timeline = ListenTimeline()

        #expect(timeline.totalCharacterCount == 0)
        #expect(timeline.secondsPerCharacter == 0.075)
    }

    /// Step 4b: the estimate is all seconds made so far divided by all characters made so far
    /// (20 characters in 2 s is 0.1; adding 20 more in 4 s makes 40 in 6 s, which is 0.15)
    @Test func secondsPerCharacterIsMeasuredFromAppendedText() {
        let twentyCharacters = String(repeating: "a", count: 20)
        var timeline = ListenTimeline()

        timeline.append(ListenSegment(verseRange: RenderedVerseRange(startVerse: 1), text: twentyCharacters),
                        sampleCount: 48_000)
        #expect(timeline.totalCharacterCount == 20)
        #expect(timeline.secondsPerCharacter == 0.1)

        timeline.append(ListenSegment(verseRange: RenderedVerseRange(startVerse: 2), text: twentyCharacters),
                        sampleCount: 96_000)
        #expect(timeline.totalCharacterCount == 40)
        #expect(timeline.secondsPerCharacter == 0.15)
    }

    /// Step 4c: when every verse already has audio, time left is exactly the unplayed audio
    @Test func secondsLeftIsExactWhenEverythingHasAudio() {
        let timeline = twoVerseTimeline()

        #expect(timeline.secondsLeft(afterSample: 30_000, unscheduledCharacterCount: 0, rate: 1) == 1.75)
    }

    /// Step 4c: at double speed the same audio takes half as long
    @Test func doubleSpeedHalvesSecondsLeft() {
        let timeline = twoVerseTimeline()

        #expect(timeline.secondsLeft(afterSample: 30_000, unscheduledCharacterCount: 0, rate: 2) == 0.875)
    }

    /// Step 4c: text without audio yet is estimated with `secondsPerCharacter`
    /// (2 s of audio + 30 characters x 0.1 s = 5 s; before any audio, 100 x 0.075 s = 7.5 s)
    @Test func secondsLeftEstimatesTextWithoutAudio() {
        var timeline = ListenTimeline()
        #expect(abs(timeline.secondsLeft(afterSample: 0, unscheduledCharacterCount: 100, rate: 1) - 7.5) < 0.000_001)

        timeline.append(ListenSegment(verseRange: RenderedVerseRange(startVerse: 1),
                                      text: String(repeating: "a", count: 20)),
                        sampleCount: 48_000)
        #expect(abs(timeline.secondsLeft(afterSample: 0, unscheduledCharacterCount: 30, rate: 1) - 5.0) < 0.000_001)
    }
}
