//
//  FakeSpeechEngine.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-08.
//

import Foundation
import Synchronization
@testable import SwiftBible

/// Stands in for `PhononSpeechEngine` in `ListenStore` tests (steps 10-15); there is no model in
/// tests. Each text becomes `samplesPerCharacter` silent samples per character, streamed in
/// chunks of at most `chunkSize` samples (80 ms at 24,000 per second, like Phonon)
nonisolated final class FakeSpeechEngine: SpeechSynthesizing {
    static let samplesPerCharacter = 100
    static let chunkSize = 1_920

    private let state = Mutex<(voice: ListenVoice?, spokenTexts: [String], spokenVoices: [ListenVoice?])>((nil, [], []))

    var voice: ListenVoice? { state.withLock { $0.voice } }

    /// Every text passed to `stream(_:)`, in order
    var spokenTexts: [String] { state.withLock { $0.spokenTexts } }

    /// The voice that was set when each text was passed to `stream(_:)`, in order
    var spokenVoices: [ListenVoice?] { state.withLock { $0.spokenVoices } }

    func setVoice(_ voice: ListenVoice) async throws {
        state.withLock { $0.voice = voice }
    }

    func stream(_ text: String) -> AsyncThrowingStream<[Float], Error> {
        state.withLock {
            $0.spokenTexts.append(text)
            $0.spokenVoices.append($0.voice)
        }
        let total = text.count * Self.samplesPerCharacter

        return AsyncThrowingStream { continuation in
            for start in stride(from: 0, to: total, by: Self.chunkSize) {
                continuation.yield([Float](repeating: 0, count: min(Self.chunkSize, total - start)))
            }
            continuation.finish()
        }
    }
}
