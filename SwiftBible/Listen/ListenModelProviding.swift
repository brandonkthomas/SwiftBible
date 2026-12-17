//
//  ListenModelProviding.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-13.
//

import Foundation

/// Provides Phonon model download/install/load operations
protocol ListenModelProviding {
    /// Is the Phonon model installed?
    var isInstalled: Bool { get }

    /// Do we have enough space to install the model?
    var hasSpaceToInstall: Bool { get }

    /// Install the Phonon model
    func install(progress: @escaping @Sendable (Double) -> Void) async throws

    /// Attempt to load the requested engine
    func loadEngine() async throws -> any SpeechSynthesizing
}
