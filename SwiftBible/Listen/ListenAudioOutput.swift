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
final class ListenAudioOutput: ListenAudioOutputting {

    // MARK: Properties

    /// Phonon's audio: mono Float32 at 24,000 samples per second
    static let format = AVAudioFormat(standardFormatWithSampleRate: Double(ListenTimeline.sampleRate),
                                      channels: 1)!

    /// What rates of speed can we set the speech to?
    static let rateRange: ClosedRange<Float> = 0.5...2

    /// What rate of speed are we currently speaking at?
    var rate: Float {
        get {
            unitTimePitch.rate
        } set {
            let clampedRate = min(max(newValue, Self.rateRange.lowerBound), Self.rateRange.upperBound)
            unitTimePitch.rate = clampedRate
        }
    }

    /// If engine is playing/configured, what is its live position?
    /// Otherwise, what is the paused position?
    var playedSampleCount: Int {
        get {
            if let engineTime = playerNode.lastRenderTime,
               let playerTime = playerNode.playerTime(forNodeTime: engineTime) {
                return Int(playerTime.sampleTime)
            } else {
                return pausedSampleTime
            }
        }
    }

    // MARK: Properties (Private)

    /// Owns the graph and talks to the audio hardware
    private let engine = AVAudioEngine()

    /// Plays buffers in the order they're scheduled
    private let playerNode = AVAudioPlayerNode()

    /// Changes playback speed without changing pitch (`rate` used in step 9d)
    private let unitTimePitch = AVAudioUnitTimePitch()

    /// Keep track of last state upon pause
    private var pausedSampleTime: Int = 0

    /// Called when system pauses audio (interruption began, headphones unplugged)
    var onSystemPause: (() -> Void)?

    /// Audio session interruption + route change observers; removed on deinit
    private var observerTokens: [any NSObjectProtocol] = []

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

        observeSystemPauses()
    }

    /// Isolated so MainActor tokens can be read here
    isolated deinit {
        for token in observerTokens {
            NotificationCenter.default.removeObserver(token)
        }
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
    func start() async throws {
        try AVAudioSession.sharedInstance().setCategory(.playback,
                                                        mode: .spokenAudio)
        if #available(iOS 27, *) {
            try await AVAudioSession.sharedInstance().activate()
        } else {
            try AVAudioSession.sharedInstance().setActive(true)
        }
        try self.startAudio()
    }

    /// Stop playback
    func stop() {
        // free up engine before trying to stop it
        playerNode.stop()
        engine.stop()
        self.tryReleaseAudio()

        // reset current state
        self.pausedSampleTime = 0
    }

    /// Pause playback at current position
    func pause() {
        // save current state
        self.pausedSampleTime = self.playedSampleCount

        // free up engine before trying to pause it
        playerNode.pause()
        engine.pause()
        self.tryReleaseAudio()
    }

    /// Resume playback from last paused position
    func resume() throws {
        // re-claim audio
        try AVAudioSession.sharedInstance().setActive(true)
        try self.startAudio()
    }

    // MARK: Functions (Private)

    private func startAudio() throws {
        try engine.start()
        playerNode.play()
    }

    /// Reports interruptions and route changes
    private func observeSystemPauses() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()

        // queue
        // .main runs the blocks on the main thread, so assumeIsolated holds
        let interruptionToken = center.addObserver(forName: AVAudioSession.interruptionNotification,
                                                   object: session,
                                                   queue: .main) { [weak self] notification in
            let shouldPause = Self.isInterruptionBegan(notification.userInfo)
            MainActor.assumeIsolated {
                if shouldPause {
                    self?.onSystemPause?()
                }
            }
        }

        let routeChangeToken = center.addObserver(forName: AVAudioSession.routeChangeNotification,
                                                  object: session,
                                                  queue: .main) { [weak self] notification in
            let shouldPause = Self.isOldDeviceUnavailable(notification.userInfo)
            MainActor.assumeIsolated {
                if shouldPause {
                    self?.onSystemPause?()
                }
            }
        }

        observerTokens = [interruptionToken, routeChangeToken]
    }

    /// Interruption handler
    nonisolated private static func isInterruptionBegan(_ userInfo: [AnyHashable: Any]?) -> Bool {
        guard let rawValue = userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: rawValue) else {
            return false
        }
        return type == .began
    }

    /// Route change handler
    nonisolated private static func isOldDeviceUnavailable(_ userInfo: [AnyHashable: Any]?) -> Bool {
        guard let rawValue = userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: rawValue) else {
            return false
        }
        return reason == .oldDeviceUnavailable
    }

    private func tryReleaseAudio() {
        Task {
            do {
                if #available(iOS 27, *) {
                    try await AVAudioSession.sharedInstance()
                        .deactivate(options: .notifyOthersOnDeactivation)
                } else {
                    try AVAudioSession.sharedInstance()
                        .setActive(false, options: .notifyOthersOnDeactivation)
                }
            } catch {
                Self.logger.error("Failed to deactivate shared AVAudioSession: \(error.localizedDescription)")
            }
        }
    }
}
