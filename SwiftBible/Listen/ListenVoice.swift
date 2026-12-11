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

    // MARK: Properties (Computed)

    var id: Self { self }

    var fileURL: URL? {
        Bundle.main.url(forResource: self.rawValue,
                        withExtension: "safetensors")
    }
}
