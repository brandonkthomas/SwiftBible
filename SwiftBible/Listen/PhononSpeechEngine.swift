//
//  PhononSpeechEngine.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-08.
//

import Foundation
import OSLog
import PhononTTS

nonisolated struct PhononSpeechEngine: SpeechSynthesizing {

    // MARK: Properties

    /// Which voice are we using?
    ///
    /// Get only; set via setVoice()
    var voice: ListenVoice? {
        ListenVoice(rawValue: phononInstance.voice)
    }

    // MARK: Properties (Private)

    /// Our stored instance
    private let phononInstance: Phonon

    /// logger
    private static let logger = Logger(subsystem: "SwiftBible", category: "PhononSpeechEngine")

    // MARK: Functions

    /// - Directory is the installed model's folder (ListenModelInstaller.modelDirectory)
    static func load(directory: URL) async throws -> PhononSpeechEngine {
        let phononInstance = try await Phonon.load(models: directory,
                                                   language: .english)
        return PhononSpeechEngine(phononInstance: phononInstance)
    }

    /// Change the selected voice
    func setVoice(_ voice: ListenVoice) async throws {
        try await phononInstance.setVoice(voice.rawValue)
    }

    /// Stream audio using the selected voice
    func stream(_ text: String) -> AsyncThrowingStream<[Float], Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let speechStats = try await phononInstance.speak(text) { continuation.yield($0) }
                    Self.logger.info("""
                                     Spoke \(text.count, privacy: .public) chars: \
                                     \(speechStats.realtimeFactor, format: .fixed(precision: 1), privacy: .public)x realtime, \
                                     first audio \(speechStats.timeToFirstAudio, privacy: .public)
                                     """)
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
