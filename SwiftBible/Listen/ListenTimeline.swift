//
//  ListenTimeline.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-11-26.
//

import Foundation

/// Records where invididual `ListenSegment`s start in the overall audio track
nonisolated struct ListenTimeline {

    /// Constant Phonon TTS samplerate
    static let sampleRate: Int = 24_000

    /// Only allow 30 future seconds to be buffered at any given time
    static let lookAheadSampleCount = 30 * Self.sampleRate

    /// Estimate for how long the model takes to read one character aloud;
    /// used while we're mid-generation to estimate time for entire passage before we finish
    /// generating and know the actual length
    static let defaultSecondsPerCharacter: TimeInterval = 0.075

    /// How many seconds will the current character count take to read aloud?
    /// (estimate while mid-generation)
    var secondsPerCharacter: TimeInterval {
        if totalCharacterCount == 0 {
            return Self.defaultSecondsPerCharacter
        } else {
            let totalSampleCountSeconds = TimeInterval(totalSampleCount) / TimeInterval(Self.sampleRate)
            return totalSampleCountSeconds / TimeInterval(totalCharacterCount)
        }
    }

    // MARK: Properties (Private)

    /// How many samples have occurred in this timeline so far?
    private(set) var totalSampleCount: Int = 0

    /// How many characters exist in this timeline's passage text so far?
    private(set) var totalCharacterCount: Int = 0

    // MARK: Properties (Private, Segment Tracking)

    /// Nested segment-tracker value struct (highly purpose-scoped)
    struct SegmentStart: Equatable {
        let segment: ListenSegment
        let startSample: Int
    }

    /// Remember which samples start at which sample counts
    private(set) var segmentStarts: [SegmentStart] = []

    // MARK: Functions

    /// Add a new segment to the timeline
    mutating func append(_ segment: ListenSegment,
                         sampleCount: Int) {
        // total so far
        segmentStarts.append(SegmentStart(segment: segment, startSample: totalSampleCount))
        // update total so far
        totalSampleCount += sampleCount
        // also add total character count of this segment
        totalCharacterCount += segment.text.count
    }

    /// Retrieve a stored/previous segment from the timeline, if one matches/exists for the
    /// given sample count
    func segment(atSample sample: Int) -> ListenSegment? {
        // nil if sample below zero OR sample is total OR sample is higher than total
        guard sample >= 0, sample < totalSampleCount else { return nil }
        return segmentStarts.last { $0.startSample <= sample }?.segment
    }

    /// How many seconds are remaining in this timeline?
    func unplayedSeconds(afterSample playedSample: Int) -> TimeInterval {
        let flooredDifference = max(totalSampleCount - playedSample, 0)
        let seconds = TimeInterval(flooredDifference) / TimeInterval(Self.sampleRate)
        return seconds
    }

    /// (seconds not played yet + characters without audio x seconds per character) / speed
    func secondsLeft(afterSample playedSample: Int,
                     unscheduledCharacterCount: Int,
                     rate: Double) -> TimeInterval {
        // sanity check; should never happen
        guard rate > 0 else { return .zero }

        let unplayedSeconds = self.unplayedSeconds(afterSample: playedSample)
        let secondsOfCharactersWithoutAudio = TimeInterval(unscheduledCharacterCount)
        return (unplayedSeconds + (secondsOfCharactersWithoutAudio * self.secondsPerCharacter)) / rate
    }
}
