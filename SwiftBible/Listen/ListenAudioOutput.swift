//
//  ListenAudioOutput.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-09.
//

import AVFoundation
import Foundation
import OSLog

/// Audio graph via AVAudioEngine (+ connected nodes)
///
/// playerNode (plays queued buffers) -> unitTimePitch (speed, pitch kept) -> mainMixerNode (speaker)
final class ListenAudioOutput {

    // MARK: Properties

    /// Phonon's audio: mono Float32 at 24,000 samples per second
    static let format = AVAudioFormat(standardFormatWithSampleRate: Double(ListenTimeline.sampleRate),
                                      channels: 1)!

    // MARK: Properties (Private)

    /// Owns the graph and talks to the audio hardware
    private let engine = AVAudioEngine()

    /// Plays buffers in the order they're scheduled
    private let playerNode = AVAudioPlayerNode()

    /// Changes playback speed without changing pitch (`rate` used in step 9d)
    private let unitTimePitch = AVAudioUnitTimePitch()

    /// logger
    private static let logger = Logger(subsystem: "SwiftBible", category: "ListenAudioOutput")

    // MARK: Init

    /// Builds the graph; the engine is started in step 9c
    init() {
        engine.attach(playerNode)
        engine.attach(unitTimePitch)
        engine.connect(playerNode, to: unitTimePitch, format: Self.format)
        // main mixer node is built-in final stop before we hit the audio device (speaker)
        engine.connect(unitTimePitch, to: engine.mainMixerNode, format: Self.format)
    }

    // MARK: Functions

    /// Copies Phonon samples into a buffer the player node accepts-- nil when there is nothing to play
    static func buffer(from samples: [Float]) -> AVAudioPCMBuffer? {
        // 0 capacity still makes a buffer so check empty input first
        // make a buffer big enough for the provided samples
        guard !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: format,
                                            frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else {
            return nil
        }

        for (index, sample) in samples.enumerated() {
            channel[index] = sample
        }

        // New buffers count as 0 frames long until told otherwise
        buffer.frameLength = AVAudioFrameCount(samples.count)
        return buffer
    }

    /// Queues one chunk after whatever is already queued
    func schedule(_ samples: [Float]) {
        guard let buffer = Self.buffer(from: samples) else {
            return
        }
        playerNode.scheduleBuffer(buffer)
    }

    /// Begin playback
    func start() throws {
        try AVAudioSession.sharedInstance().setCategory(.playback,
                                                        mode: .spokenAudio)
        try AVAudioSession.sharedInstance().setActive(true)
        try engine.start()
        playerNode.play()
    }

    /// Stop playback
    func stop() {
        // free up engine before trying to stop it
        playerNode.stop()
        engine.stop()
        do {
            try AVAudioSession.sharedInstance().setActive(false,
                                                          options: .notifyOthersOnDeactivation)
        } catch {
            Self.logger.error("Failed to deactivate shared AVAudioSession: \(error.localizedDescription)")
        }
    }

    /// Pause playback at current position
    func pause() {
        playerNode.pause()
    }

    /// Resume playback from last paused position
    func resume() throws {
        playerNode.play()
    }
}
