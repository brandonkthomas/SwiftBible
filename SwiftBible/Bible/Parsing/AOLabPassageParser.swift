//
//  AOLabPassageParser.swift
//  SwiftBible
//
//  Created by Claude on 2026-12-31.
//

import Foundation

/// Handles parsing of AO Lab chapter JSON (/api/eng_kjv/JHN/3.json)
///
/// Checked against all 1,189 KJV chapters:
/// - `line_break` blocks and `lineBreak` pieces end a paragraph. Every Psalm verse ends with one,
///   so Psalms show one verse per paragraph
/// - `hebrew_subtitle` (Psalm title) becomes its own `.title` paragraph with no verse
/// - `heading` is skipped, like the other providers' headings. The KJV only has Psalm 119's
///   Hebrew letters and the notes after the Epistles ("Written to the Romans from Corinthus")
nonisolated struct AOLabPassageParser {

    /// The KJV's paragraph mark; the API sends a paragraph break before each one too
    private static let paragraphMark = "¶"

    func parse(json: String) throws -> RenderedPassage {
        let chapter = try JSONDecoder().decode(AOLabChapterResponse.self,
                                               from: Data(json.utf8)).chapter

        let notesByID = Dictionary(chapter.footnotes.map { ($0.noteId, $0.text) },
                                   uniquingKeysWith: { first, _ in first })

        var paragraphs: [RenderedParagraph] = []
        var footnotes: [Footnote] = []
        var currentParagraph = RenderedParagraph(runs: [])

        func finishParagraph() {
            if !currentParagraph.runs.isEmpty {
                paragraphs.append(currentParagraph)
            }
            currentParagraph = RenderedParagraph(runs: [])
        }

        for block in chapter.content {
            switch block {
            case .verse(number: let number, content: let content):
                let verseRange = RenderedVerseRange(startVerse: number)
                currentParagraph.runs.append(.verseLabel(displayText: verseRange.displayText,
                                                         verseRange: verseRange))

                for inline in content {
                    switch inline {
                    case .text(let text, isWordsOfJesus: let isWordsOfJesus):
                        currentParagraph.appendText(Self.cleanedText(text),
                                                    style: isWordsOfJesus ? .wordsOfJesus : [],
                                                    verseRange: verseRange)
                    case .footnote(noteID: let noteID):
                        // a marker without its note would open an empty footnote sheet
                        guard let noteText = notesByID[noteID] else { continue }

                        currentParagraph.runs.append(.footnoteMarker(noteID, verseRange: verseRange))
                        footnotes.append(Footnote(id: noteID,
                                                  verseRange: verseRange,
                                                  text: Self.footnoteText(noteText)))
                    case .lineBreak:
                        finishParagraph()
                    case .other:
                        break
                    }
                }

            case .hebrewSubtitle(let content):
                finishParagraph()
                for case .text(let text, isWordsOfJesus: _) in content {
                    currentParagraph.appendText(Self.cleanedText(text),
                                                style: .title,
                                                verseRange: nil)
                }
                finishParagraph()

            case .lineBreak, .other:
                finishParagraph()
            }
        }

        finishParagraph()

        // an empty chapter must not be cached
        guard !paragraphs.isEmpty else {
            throw BibleRepositoryError.responseParsingError
        }

        return RenderedPassage(paragraphs: paragraphs, footnotes: footnotes)
    }

    /// Drop paragraph marks and outer whitespace
    private static func cleanedText(_ text: String) -> String {
        text.replacingOccurrences(of: paragraphMark, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// "1.6 firmament: Heb. expansion" -> "firmament: Heb. expansion"; the app shows its own reference
    private static func footnoteText(_ text: String) -> String {
        text.replacing(#/^\d+\.\d+\s+/#, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
