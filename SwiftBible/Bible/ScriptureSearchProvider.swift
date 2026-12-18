//
//  ScriptureSearchProvider.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-11-20.
//

import Foundation

nonisolated struct ScriptureSearchPage: Equatable {
    let results: [ScriptureSearchResult]
    let nextCursor: ScriptureSearchCursor?
    var suggestions: [String] = []
    var searchedInsteadFor: String? = nil
    var intent: ScriptureSearchIntent = .unknown
}

nonisolated struct ScriptureSearchResult: Equatable, Identifiable {
    var id: String {
        "\(translationID.description)_\(bookCode)_\(chapter)_\(verseRange.lowerBound)-\(verseRange.upperBound)"
    }

    let translationID: Translation.ID
    let bookCode: String
    let chapter: Int
    let verseRange: ClosedRange<Int>
    let snippet: String?

    var passageKey: BiblePassageKey {
        .init(translationID: translationID,
              bookCode: bookCode,
              chapter: chapter)
    }

    /// Does `next` pick up right where this result ends (same translation, book & chapter)?
    func isFollowed(by next: ScriptureSearchResult) -> Bool {
        translationID == next.translationID
        && bookCode == next.bookCode
        && chapter == next.chapter
        && next.verseRange.lowerBound == verseRange.upperBound + 1
    }

    /// One result spanning both verse ranges; snippets are joined with a space
    func merged(with next: ScriptureSearchResult) -> ScriptureSearchResult {
        let snippets = [snippet, next.snippet].compactMap { $0 }.filter { !$0.isEmpty }
        return ScriptureSearchResult(translationID: translationID,
                                     bookCode: bookCode,
                                     chapter: chapter,
                                     verseRange: verseRange.lowerBound...next.verseRange.upperBound,
                                     snippet: snippets.isEmpty ? nil : snippets.joined(separator: " "))
    }
}

extension Array where Element == ScriptureSearchResult {
    /// Combine back-to-back results for consecutive verses into one result
    /// (i.e. Galatians 5:21, 5:22 ... 5:25 => Galatians 5:21-25), keeping the provider's order
    nonisolated func mergingConsecutiveVerses() -> [ScriptureSearchResult] {
        var mergedResults: [ScriptureSearchResult] = []
        for result in self {
            if let last = mergedResults.last, last.isFollowed(by: result) {
                mergedResults[mergedResults.count - 1] = last.merged(with: result)
            } else {
                mergedResults.append(result)
            }
        }
        return mergedResults
    }
}

/// Keep in sync w/ YouVersionSearchVerseUserIntentResponse
nonisolated enum ScriptureSearchIntent: Equatable {
    case unknown
    case text
    case topical
    case reference
}

nonisolated enum ScriptureSearchCursor: Equatable {
    /// for YouVersion
    case pageToken(String)
    /// for Crossway
    case pageNumber(Int)
}

nonisolated enum ScriptureSearchError: Error, Equatable {
    case unsupportedTranslation
}
