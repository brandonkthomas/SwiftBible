//
//  AOLabBibleRepository.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-31.
//

import Foundation
import OSLog

/// Responsible for KJV translation from AO Lab's Free Use Bible API (https://bible.helloao.org)
///
/// Terms (https://bible.helloao.org/docs/terms/): no key, no usage limits, no cache limits
/// API has no search, so supportsSearch keeps its default (false)
final class AOLabBibleRepository: BibleRepository {

    static let kjvTranslation = Translation(
        id: 1, // YouVersion's KJV ID, like the other routed translations
        abbreviation: "KJV",
        title: "King James Version",
        languageTag: "en",
        license: AOLabBibleRepository.kjvCopyrightNotice,
        promotionalText: nil,
        availableBookCodes: BookDefaults.defaultBooks.map { $0.code }
    )

    /// Not required by AO Lab
    /// without notice, Acknowledgments view will look for one then send user to YV site
    static let kjvCopyrightNotice = """
        The King James Version is in the public domain, except in the United Kingdom, where the \
        Crown holds printing rights.
        """

    // MARK: Properties (Private)

    /// AO Lab ID for KJV (used in request paths)
    private static let kjvApiID = "eng_kjv"

    private static let books: [Book] = BookDefaults.defaultBooks

    private static let logger = Logger(subsystem: "SwiftBible",
                                       category: "AOLabBibleRepository")

    private let baseURL: URL
    private let urlSession: URLSession

    // MARK: Init

    init(baseURL: URL,
         urlSession: URLSession) {
        self.baseURL = baseURL
        self.urlSession = urlSession
    }

    // MARK: Functions

    /// hardcoded KJV translation (English only)
    func translations(languageTag: String? = "en") -> [Translation] {
        guard languageTag == "en" || languageTag == nil else {
            return []
        }

        return [Self.kjvTranslation]
    }

    /// Load all available Books + Chapters for KJV (uses defaults)
    ///
    /// Verses are omitted
    func books(for translationID: Translation.ID) async throws -> [Book] {
        guard translationID == Self.kjvTranslation.id else {
            throw BibleRepositoryError.invalidTranslation
        }

        return Self.books
    }

    /// Load chapter for a given ScriptureReference
    ///
    /// - AO Lab returns JSON, not HTML
    /// - Passage.htmlContent holds raw JSON (TODO: convert "htmlContent" to "content" and add enum contentType)
    func passage(for reference: ScriptureReference) async throws -> Passage {
        Self.logger.debug("ENTRY AOLabBibleRepository.passage(reference.passageID: \(reference.passageID, privacy: .public))")

        guard reference.translationID == Self.kjvTranslation.id else {
            throw BibleRepositoryError.invalidTranslation
        }

        let book = try Self.book(for: reference)

        let data = try await HttpRequest.fetchData(url: try passageUrl(for: reference),
                                                   httpMethod: "GET",
                                                   headers: [:],
                                                   urlSession: urlSession)

        guard let json = String(data: data, encoding: .utf8) else {
            throw BibleRepositoryError.responseParsingError
        }

        return Passage(id: reference.passageID,
                       reference: "\(book.displayName) \(reference.chapter)",
                       htmlContent: json)
    }

    func renderedPassage(from passage: Passage,
                         translationID: Translation.ID) throws -> RenderedPassage {
        try AOLabPassageParser().parse(json: passage.htmlContent)
    }

    // MARK: Functions (Local)

    /// Build full request URL for Passage request i.e. /api/eng_kjv/JHN/3.json
    ///
    /// Leave internal so tests can call this
    func passageUrl(for reference: ScriptureReference) throws -> URL {
        let book = try Self.book(for: reference)

        // AO Lab uses the same USFM book codes as the app
        return baseURL.appending(path: "api/\(Self.kjvApiID)/\(book.code)/\(reference.chapter).json")
    }

    // MARK: Functions (Private Helpers)

    private static func book(for reference: ScriptureReference) throws -> Book {
        guard let book = Self.books.first(where: { $0.code == reference.bookCode }) else {
            throw BibleRepositoryError.invalidBook
        }

        return book
    }
}
