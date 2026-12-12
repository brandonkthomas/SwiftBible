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
    }

    ///
    private(set) var timeline: ListenTimeline = ListenTimeline()

    ///
    private(set) var playbackTask: Task<Void, Never>?

    /// Audio engine implementation
    private let engine: any SpeechSynthesizing

    /// Audio output implementation
    private let output: any ListenAudioOutputting

    private static let logger = Logger(subsystem: "SwiftBible", category: "ListenStore")

    // MARK: Init

    init(engine: SpeechSynthesizing,
         output: ListenAudioOutputting) {
        self.engine = engine
        self.output = output
    }

    // MARK: Functions

    /// Begin playback, given a list of segments
    func play(segments: [ListenSegment]) {
        // stop any existing passages first
        self.stop()

        do {
            // start
            try output.start()
            self.state = .playing

            // create + store playback task
            self.playbackTask = Task<Void, Never> {
                do {
                    // loop over each segment (verses)
                    for segment in segments {
                        // ensure that we haven't been cancelled
                        guard !Task.isCancelled else { return }

                        var sampleCount = 0
                        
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
        output.stop()
        timeline = ListenTimeline()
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
}
