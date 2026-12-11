//
//  SpeechSynthesizing.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-08.
//

import Foundation

/// Protocol used to turn text into audio (implemented by PhononSpeechEngine / FakeSpeechEngine)
///
/// - Sendable makes this thread-safe & values shareable across concurrent contexts w/o
/// introducing risk of data races
nonisolated protocol SpeechSynthesizing: Sendable {

    /// Which voice are we using?
    var voice: ListenVoice? { get }

    /// Change the selected voice
    func setVoice(_ voice: ListenVoice) async throws

    /// Stream audio using the selected voice
    func stream(_ text: String) -> AsyncThrowingStream<[Float], Error>
}
