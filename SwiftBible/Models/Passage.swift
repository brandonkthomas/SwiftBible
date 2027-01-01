//
//  Passage.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 6/30/26.
//

// Codable used for DiskPassageCache
nonisolated struct Passage: Identifiable, Equatable, Codable {
    /// i.e. "GEN.1"
    let id: String
    /// i.e. "Genesis 1"
    let reference: String
    /// Provider's own markup: HTML, or JSON for the KJV (AO Lab)
    let htmlContent: String
}

enum PassageLoadState: Equatable {
    case idle
    case loading
    case loaded
    /// No connection; reloads when the network returns
    case offline
    case failed(String)
}
