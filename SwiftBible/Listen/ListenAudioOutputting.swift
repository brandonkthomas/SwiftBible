//
//  ListenAudioOutputting.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-09.
//

import Foundation

/// - AnyObject: limit to classes
protocol ListenAudioOutputting: AnyObject {
    /// Playback speed (can be changed live)
    var rate: Float { get set }

    /// How many source samples have played?
    var playedSampleCount: Int { get }

    /// What should we do when the system requests a pause?
    var onSystemPause: (() -> Void)? { get set }

    /// What should we do when the system stops the engine?
    var onEngineStopped: (() -> Void)? { get set }

    /// Begin playing
    func start() async throws

    /// Queues one chunk
    func schedule(_ samples: [Float])

    /// Pauses playback
    func pause()

    /// Reactivates session (can fail)
    func resume() throws

    /// Stops playback
    func stop()
}
