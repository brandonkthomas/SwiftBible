//
//  SpeechSynthesizingTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-08.
//

import Foundation
import Testing
@testable import SwiftBible

/// The protocol has no behavior of its own. These tests use it only through
/// `any SpeechSynthesizing`, so they compile only when its shape matches what `ListenStore`
/// (steps 10-15) will call
struct SpeechSynthesizingTests {

    // MARK: Step 8a

    /// "In the beginning God created the heaven and the earth." is 54 characters x 100 = 5,400
    /// samples: two full 1,920-sample chunks, then the 1,560 left over
    @Test func streamYieldsChunksInOrder() async throws {
        let fake = FakeSpeechEngine()
        let engine: any SpeechSynthesizing = fake
        let text = "In the beginning God created the heaven and the earth."

        var chunkSizes: [Int] = []
        for try await chunk in engine.stream(text) {
            chunkSizes.append(chunk.count)
        }

        #expect(chunkSizes == [1_920, 1_920, 1_560])
        #expect(fake.spokenTexts == [text])
    }

    /// Phonon starts on the first name in its sorted voice list, which can be one of its 38
    /// built-in voices; that has no `ListenVoice`, so the fake starts at nil
    @Test func setVoiceChangesVoice() async throws {
        let engine: any SpeechSynthesizing = FakeSpeechEngine()
        #expect(engine.voice == nil)

        try await engine.setVoice(.paul)

        #expect(engine.voice == .paul)
    }
}
