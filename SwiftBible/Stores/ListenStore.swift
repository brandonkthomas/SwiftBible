//
//  ListenStore.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-11.
//

import Foundation
import OSLog

/// Observable feature state for Listen feature
@Observable
final class ListenStore {

    // MARK: Properties (Private)

    /// Current state (idle/playing/paused)
    private(set) var state: State = .idle
    enum State: Equatable {
        case idle
        case playing
        case paused
        case finished
    }

    /// Collection of verses to play
    private(set) var timeline: ListenTimeline = ListenTimeline()

    /// Closure for playback data creation
    private(set) var playbackTask: Task<Void, Never>?

    /// Closure for position polling task
    private(set) var positionTask: Task<Void, Never>?

    /// Audio engine implementation
    private let engine: any SpeechSynthesizing

    /// Audio output implementation
    private let output: any ListenAudioOutputting

    /// How long to wait before allowing playback to re-buffer
    private let pollInterval: Duration

    /// What is the current verse that we're reading, if anything? (also nil for titles)
    private(set) var currentVerse: Int?

    /// How many seconds are remaining in the current timeline (if any)?
    private(set) var secondsLeft: TimeInterval?

    /// How many segments do we have?
    private var segments: [ListenSegment] = []

    /// Which voice does the next play use?
    private(set) var voice: ListenVoice?

    private static let logger = Logger(subsystem: "SwiftBible", category: "ListenStore")

    // MARK: Init

    init(engine: SpeechSynthesizing,
         output: ListenAudioOutputting,
         pollInterval: Duration = .milliseconds(250)) {
        self.engine = engine
        self.output = output
        self.pollInterval = pollInterval
    }

    // MARK: Functions

    /// Begin playback, given a list of segments
    func play(segments: [ListenSegment]) {
        // stop any existing passages first
        self.stop()

        // keep track of all segments for later use
        self.segments = segments

        do {
            // start
            try output.start()
            self.state = .playing

            // create + store position task (update position then wait)
            self.positionTask = Task<Void, Never> {
                do {
                    while !Task.isCancelled {
                        // update position then sleep
                        self.updatePosition()
                        try await Task.sleep(for: pollInterval)
                    }
                } catch is CancellationError {
                    Self.logger.debug("Position task cancelled (non-issue)")
                } catch {
                    Self.logger.error("Position task failed: \(error.localizedDescription)")
                }
            }

            // create + store playback task
            self.playbackTask = Task<Void, Never> {
                do {
                    // change preferred voice if necessary before segment loop
                    if let preferredVoice = self.voice,
                       preferredVoice != engine.voice {
                        try await engine.setVoice(preferredVoice)
                    }

                    // loop over each segment (verses)
                    for segment in segments {
                        // ensure that we haven't been cancelled
                        guard !Task.isCancelled else { return }

                        var sampleCount = 0

                        // sleep if we've hit max look-ahead buffer time
                        while timeline.totalSampleCount - output.playedSampleCount
                                >= ListenTimeline.lookAheadSampleCount {
                            try await Task.sleep(for: pollInterval)
                        }

                        // loop over this segment's audio stream chunks
                        // Schedule them and add to local sampleCount total
                        for try await chunk in engine.stream(segment.text) {
                            // ensure AGAIN that we haven't been cancelled
                            guard !Task.isCancelled else { return }

                            output.schedule(chunk)
                            sampleCount += chunk.count
                        }

                        // ensure FINALLY that we haven't been cancelled
                        guard !Task.isCancelled else { return }

                        // append this segment + its total samples to timeline
                        timeline.append(segment, sampleCount: sampleCount)
                    }
                } catch is CancellationError {
                    Self.logger.debug("Playback task cancelled (non-issue)")
                } catch {
                    Self.logger.error("Playback task failed: \(error.localizedDescription)")
                }
            }
        } catch {
            Self.logger.error("Output failed to start: \(error.localizedDescription)")
            self.state = .idle
        }
    }

    /// Stop playback
    func stop() {
        playbackTask?.cancel()
        positionTask?.cancel()
        output.stop()

        currentVerse = nil
        timeline = ListenTimeline()
        secondsLeft = nil
        segments = []
        state = .idle
    }

    /// Pause playback if currently playing
    func pause() {
        guard case .playing = self.state else { return }

        output.pause()
        self.state = .paused
    }

    /// Resume playback from last position
    func resume() {
        guard case .paused = self.state else { return }

        do {
            try output.resume()
            self.state = .playing
        } catch {
            Self.logger.error("Playback failed to resume: \(error.localizedDescription)")
        }
    }

    /// Computes current timeline segment from played sample time, then assigns that segment's
    /// start verse to self.currentVerse
    func updatePosition() {
        let playedSampleCount = output.playedSampleCount

        // current verse
        let segment = timeline.segment(atSample: playedSampleCount)
        self.currentVerse = segment?.verseRange?.startVerse

        // seconds remaining
        let synthesizedSegmentCount = timeline.segmentStarts.count
        let unsynthesizedSegments = segments.dropFirst(synthesizedSegmentCount)
        let totalUnsynthesizedSegmentCharacters = unsynthesizedSegments.reduce(0) { $0 + $1.text.count }

        self.secondsLeft = timeline.secondsLeft(afterSample: playedSampleCount,
                                                unscheduledCharacterCount: totalUnsynthesizedSegmentCharacters,
                                                rate: Double(output.rate))

        // mark finished if we meet criteria
        // 1. Playing
        // 2. every segment is in the timeline
        if case .playing = state,
           segments.count == timeline.segmentStarts.count,
           playedSampleCount >= timeline.totalSampleCount {
            self.stop()
            self.state = .finished
        }
    }

    /// Change the preferred ListenVoice
    func setVoice(_ voice: ListenVoice) {
        // do nothing if we requested the same voice again
        if voice == self.voice { return }

        // otherwise, set the preferred new voice & stop playing if currently playing
        self.voice = voice
        if state == .playing || state == .paused {
            self.stop()
        }
    }

    /// Change the preferred speaking rate
    func setRate(_ rate: Float) {
        output.rate = rate
    }
}
