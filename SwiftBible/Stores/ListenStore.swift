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
        /// Double = percent completion
        case downloading(Double)
        case needsConstrainedDownloadConfirmation
        case preparing
        case idle
        case playing
        case paused
        case finished
        case failed(ListenFailure)
    }

    /// Listen State errors
    enum ListenFailure: Equatable {
        /// Model download failure
        case downloadFailed
        /// Model requires more storage space
        case needsFreeStorageSpace
        /// Cannot download model due to being offline
        case offline
        /// Model load failure
        case loadFailed
    }

    /// Collection of verses to play
    private(set) var timeline: ListenTimeline = ListenTimeline()

    /// Closure for playback data creation
    private(set) var playbackTask: Task<Void, Never>?

    /// Closure for position polling task
    private(set) var positionTask: Task<Void, Never>?

    /// Audio model implementation
    private let model: any ListenModelProviding

    /// Audio engine implementation
    private var engine: (any SpeechSynthesizing)?

    /// Network status implementation (from alternative init overload)
    private let networkStatus: any NetworkStatusProviding

    /// Audio output implementation
    private let output: any ListenAudioOutputting

    /// How long to wait before allowing playback to re-buffer
    private let pollInterval: Duration

    /// What is the current verse that we're reading, if anything? (also nil for titles)
    private(set) var currentVerseRange: ClosedRange<Int>?

    /// How many seconds are remaining in the current timeline (if any)?
    private(set) var secondsLeft: TimeInterval?

    /// 0...1 playback progress through the whole passage. nil when there's no estimate yet
    var progress: Double? {
        guard let secondsLeft else { return nil }

        let rate = Double(output.rate)
        guard rate > 0 else { return nil }

        let elapsed = Double(output.playedSampleCount) / Double(ListenTimeline.sampleRate) / rate
        let total = elapsed + secondsLeft
        guard total > 0 else { return nil }

        return min(max(elapsed / total, 0), 1)
    }

    /// Index into `segments` of the segment being heard
    ///
    /// - Only moves forward (engine reports 0 played samples when stopped)
    private var currentSegmentIndex = 0

    /// How many segments do we have?
    private var segments: [ListenSegment] = []

    /// Which passage do our current segments belong to?
    private(set) var passage: BiblePassageKey?

    /// Which voice does the next play use?
    private(set) var voice: ListenVoice?

    /// Have we confirmed downloads (while in Low Data Mode)?
    private(set) var constrainedDownloadWasConfirmed: Bool = false

    private static let logger = Logger(subsystem: "SwiftBible", category: "ListenStore")

    // MARK: Init

    /// Init overload w/ NetworkStatusProviding
    init(model: any ListenModelProviding,
         networkStatus: any NetworkStatusProviding,
         output: ListenAudioOutputting,
         pollInterval: Duration = .milliseconds(250)) {
        self.model = model
        self.networkStatus = networkStatus
        self.output = output
        self.pollInterval = pollInterval

        self.output.onSystemPause = { [weak self] in
            if case .playing = self?.state {
                self?.pause()
            }
        }

        self.output.onEngineStopped = { [weak self] in
            if case .playing = self?.state {
                self?.restartFromCurrentSegment()
            }
        }
    }

    // MARK: Functions

    /// Begin playback, given a list of segments
    func play(segments: [ListenSegment],
              passage: BiblePassageKey) {
        // stop any existing passages first
        self.stop()

        // keep track of all segments / passage for later use
        self.segments = segments
        self.passage = passage

        self.state = .preparing

        // create + store position task (update position then wait)
        self.positionTask = Task<Void, Never> {
            do {
                // infinite loop while we're an active task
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
                // (1/5) check for model download state first
                if engine == nil && !model.isInstalled {
                    // before downloading, ensure we're online
                    guard await networkStatus.isOnline else {
                        // ensure that we haven't been cancelled
                        if !Task.isCancelled {
                            stop()
                            state = .failed(.offline)
                        }
                        return
                    }

                    // ensure that we haven't been cancelled
                    guard !Task.isCancelled else { return }

                    // before downloading, make sure we have enough space
                    guard model.hasSpaceToInstall else {
                        // ensure that we haven't been cancelled
                        if !Task.isCancelled {
                            stop()
                            state = .failed(.needsFreeStorageSpace)
                        }
                        return
                    }

                    // before downloading, if we're in low data mode, ask user for permission
                    // until they agree
                    if networkStatus.isInLowDataMode && !self.constrainedDownloadWasConfirmed {
                        // ensure that we haven't been cancelled
                        if !Task.isCancelled {
                            stop()
                            state = .needsConstrainedDownloadConfirmation
                        }
                        return
                    }

                    // we're online + accepted low data + have enough space; begin download attempt
                    state = .downloading(0)

                    do {
                        try await model.install(progress: { progress in
                            // need closure's logic to be on MainActor so we can touch the
                            // store's properties
                            Task { @MainActor in
                                if case .downloading = self.state {
                                    self.state = .downloading(progress)
                                }
                            }
                        })
                    } catch {
                        Self.logger.error("Failed to download model: \(error.localizedDescription)")

                        // ensure that we haven't been cancelled
                        if !Task.isCancelled {
                            stop()
                            state = error.isOfflineError ? .failed(.offline) : .failed(.downloadFailed)
                        }

                        return
                    }

                    // ensure that we haven't been cancelled
                    guard !Task.isCancelled else { return }

                    // begin preparation
                    state = .preparing
                }

                // (2/5) model is installed; make sure engine is loaded
                if engine == nil {
                    do {
                        engine = try await model.loadEngine()
                    } catch {
                        Self.logger.error("Failed to load engine: \(error.localizedDescription)")

                        // ensure that we haven't been cancelled
                        if !Task.isCancelled {
                            stop()
                            state = .failed(.loadFailed)
                        }

                        return
                    }
                }

                // Cancelled tasks should never write state... sanity check
                guard !Task.isCancelled else { return }

                // ensure engine load worked
                guard let engine else {
                    state = .failed(.loadFailed)
                    return
                }

                // (3/5) engine is loaded; lets begin
                try await output.start()
                guard !Task.isCancelled else { return }
                state = .playing

                // (4/5) change preferred voice if necessary before segment loop
                if let preferredVoice = self.voice,
                   preferredVoice != engine.voice {
                    try await engine.setVoice(preferredVoice)
                }

                // (5/5) loop over each segment's verse(s) and schedule them for playback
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
                stop()
            }
        }
    }

    /// Stop playback
    func stop() {
        playbackTask?.cancel()
        positionTask?.cancel()
        output.stop()

        currentVerseRange = nil
        currentSegmentIndex = 0
        timeline = ListenTimeline()
        secondsLeft = nil
        segments = []
        passage = nil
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

    /// Re-speaks the passage from the start of the segment being heard
    /// Used when audio route changes (headphones connect) which stops engine and drops its queued audio
    func restartFromCurrentSegment() {
        guard case .playing = state, let passage else { return }

        // capture before play() calls stop(), which resets the index
        let remainingSegments = Array(segments.dropFirst(currentSegmentIndex))

        play(segments: remainingSegments,
             passage: passage)
    }

    /// Computes current timeline segment from played sample time, then assigns that segment's
    /// start verse to self.currentVerseRange
    func updatePosition() {
        let playedSampleCount = output.playedSampleCount

        // current verse
        let segment = timeline.segment(atSample: playedSampleCount)
        self.currentVerseRange = segment?.verseRange?.closedRange

        // index is same for `segments` and `segmentStarts`
        if let index = timeline.segmentStarts.lastIndex(where: { $0.startSample <= playedSampleCount }) {
            currentSegmentIndex = max(currentSegmentIndex, index)
        }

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

    /// Mark download as confirmed (for Low Data Mode)
    func confirmDownload() {
        // only proceed w/ confirm action if we actually do need confirmation
        guard case .needsConstrainedDownloadConfirmation = state else {
            return
        }
        constrainedDownloadWasConfirmed = true
    }

    /// When Reader changes its selected passage, we need to stop playback for that passage
    /// (if it was playing)
    func readerSelected(_ passage: BiblePassageKey) {
        if self.state != .idle && self.passage != passage {
            stop()
        }
    }
}

extension ListenStore.State {
    var keepsScreenAwake: Bool {
        switch self {
        case .playing,
             .downloading(_),
             .preparing:
            true
        case .paused,
             .finished,
             .idle,
             .needsConstrainedDownloadConfirmation,
             .failed(_):
            false
        }
    }
}
