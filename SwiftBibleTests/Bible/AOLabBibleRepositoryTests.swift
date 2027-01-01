//
//  AOLabBibleRepositoryTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-31.
//

import Foundation
import Testing
@testable import SwiftBible

@MainActor
struct AOLabBibleRepositoryTests {

    private let kjvID = AOLabBibleRepository.kjvTranslation.id
    private let unknownID = 3034

    // MARK: Passage URL

    @Test(arguments: [
        ("JHN", 3, "https://bible.helloao.org/api/eng_kjv/JHN/3.json"),
        ("1SA", 1, "https://bible.helloao.org/api/eng_kjv/1SA/1.json")
    ])
    func passageUrlUsesBookCodeAndChapter(bookCode: String, chapter: Int, expectedURL: String) throws {
        let reference = try makeReference(bookCode: bookCode, chapter: chapter)

        #expect(try makeRepository().passageUrl(for: reference).absoluteString == expectedURL)
    }

    @Test func unknownBookCodeThrowsInvalidBook() throws {
        let reference = try makeReference(bookCode: "XYZ", chapter: 1)

        let error = #expect(throws: BibleRepositoryError.self) {
            try makeRepository().passageUrl(for: reference)
        }

        guard case .invalidBook = error else {
            Issue.record("Expected invalidBook, got \(String(describing: error))")
            return
        }
    }

    /// Throws before any request is made
    @Test func passageForUnknownTranslationThrows() async throws {
        let reference = try #require(ScriptureReference(translationID: unknownID, bookCode: "JHN", chapter: 3))

        await #expect(throws: BibleRepositoryError.self) {
            try await makeRepository().passage(for: reference)
        }
    }

    // MARK: Translations

    /// Saved positions and annotations store the translation ID, so KJV must stay 1
    @Test(arguments: ["en", nil] as [String?])
    func englishOrNilLanguageTagReturnsKJV(languageTag: String?) throws {
        let translations = try makeRepository().translations(languageTag: languageTag)

        #expect(translations.map(\.id) == [1])
        #expect(translations.map(\.abbreviation) == ["KJV"])
    }

    @Test func nonEnglishLanguageTagReturnsEmpty() throws {
        #expect(try makeRepository().translations(languageTag: "es").isEmpty)
    }

    /// Without a notice, Acknowledgments tells the user to contact YouVersion
    @Test func kjvHasCopyrightNotice() {
        #expect(AOLabBibleRepository.kjvTranslation.copyrightNotice?.contains("public domain") == true)
    }

    /// The picker must not also list the KJV as unavailable
    @Test func kjvIsNotListedAsUnavailable() {
        #expect(!DisabledTranslation.english.contains { $0.abbreviation == "KJV" })
    }

    // MARK: Books

    @Test func booksReturnsFullCanon() async throws {
        #expect(try await makeRepository().books(for: kjvID).count == 66)
    }

    @Test func booksForUnknownTranslationThrows() async throws {
        await #expect(throws: BibleRepositoryError.self) {
            try await makeRepository().books(for: unknownID)
        }
    }

    // MARK: Cache Policy and Search

    /// AO Lab's terms allow caching without a limit; its API has no search
    @Test func cacheIsUnlimitedAndSearchIsUnsupported() throws {
        let repository = try makeRepository()

        #expect(repository.passageCachePolicy(for: kjvID) == .unlimited)
        #expect(!repository.supportsSearch(translationID: kjvID))
    }

    // MARK: Rendered Passage

    /// PassageHTMLParser (the protocol's default) would fail on JSON
    @Test func renderedPassageUsesAOLabParser() throws {
        let passage = Passage(id: "JHN.3",
                              reference: "John 3",
                              htmlContent: #"{"chapter": {"number": 3, "content": [{"type": "verse", "number": 1, "content": ["Alpha text."]}], "footnotes": []}}"#)

        let renderedPassage = try makeRepository().renderedPassage(from: passage, translationID: kjvID)

        #expect(renderedPassage.paragraphs.first?.runs == [
            .verseLabel(displayText: "1", verseRange: .init(startVerse: 1)),
            .text("Alpha text.", verseRange: .init(startVerse: 1))
        ])
    }

    // MARK: Functions (Private Helpers)

    private func makeRepository() throws -> AOLabBibleRepository {
        AOLabBibleRepository(baseURL: try #require(URL(string: "https://bible.helloao.org")),
                             urlSession: .shared)
    }

    private func makeReference(bookCode: String, chapter: Int) throws -> ScriptureReference {
        try #require(ScriptureReference(translationID: kjvID, bookCode: bookCode, chapter: chapter))
    }
}
