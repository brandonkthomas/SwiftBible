//
//  AOLabPassageParserTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-31.
//

import Testing
@testable import SwiftBible

struct AOLabPassageParserTests {

    private let parser = AOLabPassageParser()

    // MARK: Fixtures (made-up text, real AO Lab JSON shapes)

    private func chapterJSON(content: String, footnotes: String = "") -> String {
        """
        {"translation": {"id": "eng_kjv"}, "book": {"id": "GEN"}, "numberOfVerses": 2,
         "chapter": {"number": 1, "content": [\(content)], "footnotes": [\(footnotes)]}}
        """
    }

    // MARK: Verses and paragraphs

    /// line_break starts a new paragraph, and the KJV's own paragraph mark is removed
    @Test func lineBreakSplitsParagraphsAndParagraphMarkIsRemoved() throws {
        let passage = try parser.parse(json: chapterJSON(content: """
            {"type": "line_break", "paragraph": "p"},
            {"type": "verse", "number": 1, "content": ["Alpha text."]},
            {"type": "verse", "number": 2, "content": ["Beta text."]},
            {"type": "line_break", "paragraph": "p"},
            {"type": "verse", "number": 3, "content": ["¶ Gamma text."]}
            """))

        #expect(passage.paragraphs == [
            RenderedParagraph(runs: [
                .verseLabel(displayText: "1", verseRange: .init(startVerse: 1)),
                .text("Alpha text.", verseRange: .init(startVerse: 1)),
                .verseLabel(displayText: "2", verseRange: .init(startVerse: 2)),
                .text("Beta text.", verseRange: .init(startVerse: 2))
            ]),
            RenderedParagraph(runs: [
                .verseLabel(displayText: "3", verseRange: .init(startVerse: 3)),
                .text("Gamma text.", verseRange: .init(startVerse: 3))
            ])
        ])
    }

    /// Luke 13 has a verse starting with a lone "¶" followed by red-letter text
    @Test func wordsOfJesusAreStyledAndLoneParagraphMarkLeavesNoRun() throws {
        let passage = try parser.parse(json: chapterJSON(content: """
            {"type": "verse", "number": 1, "content": ["Alpha said,", {"text": "Beta text.", "wordsOfJesus": true}]},
            {"type": "verse", "number": 2, "content": ["¶", {"text": "Gamma text.", "wordsOfJesus": true}]}
            """))

        #expect(passage.paragraphs.map(\.runs) == [[
            .verseLabel(displayText: "1", verseRange: .init(startVerse: 1)),
            .text("Alpha said,", verseRange: .init(startVerse: 1)),
            .styledText("Beta text.", style: .wordsOfJesus, verseRange: .init(startVerse: 1)),
            .verseLabel(displayText: "2", verseRange: .init(startVerse: 2)),
            .styledText("Gamma text.", style: .wordsOfJesus, verseRange: .init(startVerse: 2))
        ]])
    }

    /// The title is its own paragraph with no verse; each Psalm verse ends with a lineBreak
    @Test func psalmTitleAndLinesAreSeparateParagraphs() throws {
        let passage = try parser.parse(json: chapterJSON(content: """
            {"type": "hebrew_subtitle", "content": ["A Psalm of Alpha."]},
            {"type": "verse", "number": 1, "content": [{"text": "Beta line.", "poem": 1}, {"lineBreak": true}]},
            {"type": "verse", "number": 2, "content": [{"text": "Gamma line.", "poem": 1}]}
            """))

        #expect(passage.paragraphs.map(\.runs) == [
            [.styledText("A Psalm of Alpha.", style: .title, verseRange: nil)],
            [.verseLabel(displayText: "1", verseRange: .init(startVerse: 1)),
             .text("Beta line.", verseRange: .init(startVerse: 1))],
            [.verseLabel(displayText: "2", verseRange: .init(startVerse: 2)),
             .text("Gamma line.", verseRange: .init(startVerse: 2))]
        ])
    }

    // MARK: Footnotes

    /// The note's own "1.6 " reference is removed, because the app shows one already
    @Test func footnoteGetsMarkerAndTextWithoutReference() throws {
        let passage = try parser.parse(json: chapterJSON(
            content: #"{"type": "verse", "number": 6, "content": ["Alpha text.", {"noteId": 12}]}"#,
            footnotes: #"{"noteId": 12, "caller": "+", "text": "1.6 alpha: Heb. beta", "reference": {"chapter": 1, "verse": 6}}"#))

        #expect(passage.paragraphs.first?.runs.last == .footnoteMarker(12, verseRange: .init(startVerse: 6)))
        #expect(passage.footnotes.map(\.id) == [12])
        #expect(passage.footnotes.map(\.text) == ["alpha: Heb. beta"])
        #expect(passage.footnotes.map(\.verseRange) == [.init(startVerse: 6)])
    }

    // MARK: Skipped and unknown content

    /// Headings are skipped, and a type the API adds later must not fail the whole chapter
    @Test func headingsAndUnknownTypesAreSkipped() throws {
        let passage = try parser.parse(json: chapterJSON(content: """
            {"type": "heading", "content": ["ALEPH."]},
            {"type": "future_block", "content": 5},
            {"type": "verse", "number": 1, "content": ["Alpha text.", {"futureInline": true}]}
            """))

        #expect(passage.paragraphs.map(\.runs) == [[
            .verseLabel(displayText: "1", verseRange: .init(startVerse: 1)),
            .text("Alpha text.", verseRange: .init(startVerse: 1))
        ]])
    }

    /// BiblePassageStore saves only passages that parse, so neither may be accepted
    @Test(arguments: [
        #"{"chapter": {"number": 1, "content": [], "footnotes": []}}"#,
        "<div>HTML saved by another provider</div>"
    ])
    func emptyChapterAndOtherProvidersMarkupThrow(json: String) {
        #expect(throws: (any Error).self) {
            try parser.parse(json: json)
        }
    }
}
