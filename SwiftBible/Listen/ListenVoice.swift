//
//  ListenVoice.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-08.
//

import Foundation

nonisolated enum ListenVoice: String, CaseIterable, Identifiable {
    case martha = "Martha"
    case paul = "Paul"
    case sophie = "Sophie"
    case heath = "Heath"

    /// Built-in default preset
    static let `default`: ListenVoice = .martha

    // MARK: Properties (Computed)

    var id: Self { self }

    var fileURL: URL? {
        Bundle.main.url(forResource: self.rawValue,
                        withExtension: "safetensors")
    }
}
