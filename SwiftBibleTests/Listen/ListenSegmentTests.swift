//
//  ListenSegmentTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-11-25.
//

import Testing
@testable import SwiftBible

struct ListenSegmentTests {

    private let verse1 = RenderedVerseRange(startVerse: 1)
    private let verse2 = RenderedVerseRange(startVerse: 2)

    /// Segments follow reading order with only the words to speak: titles first, one segment per
    /// title paragraph, then one per verse; verse labels and footnote markers are dropped, and
    /// styled runs (divine name, words of Jesus) are spoken like plain text
    @Test func segmentsFollowReadingOrderWithoutLabelsOrMarkers() {
        let passage = RenderedPassage(paragraphs: [
            RenderedParagraph(runs: [
                .styledText("A song to the", style: .title, verseRange: nil),
                .styledText("Lord", style: [.title, .divineName], verseRange: nil)
            ]),
            RenderedParagraph(runs: [
                .styledText("For the choir", style: .title, verseRange: nil)
            ]),
            RenderedParagraph(runs: [
                .verseLabel(displayText: "1", verseRange: verse1),
                .text("Alpha text.", verseRange: verse1),
                .footnoteMarker(0, verseRange: verse1),
                .verseLabel(displayText: "2", verseRange: verse2),
                .styledText("Beta", style: .wordsOfJesus, verseRange: verse2),
                .text("text.", verseRange: verse2)
            ])
        ], footnotes: [])

        #expect(passage.listenSegments() == [
            ListenSegment(verseRange: nil, text: "A song to the Lord"),
            ListenSegment(verseRange: nil, text: "For the choir"),
            ListenSegment(verseRange: verse1, text: "Alpha text."),
            ListenSegment(verseRange: verse2, text: "Beta text.")
        ])
    }

    /// A combined verse ("16–17") is spoken as one segment that keeps its whole range
    @Test func combinedVerseIsOneSegment() {
        let verses16to17 = RenderedVerseRange(startVerse: 16, endVerse: 17)
        let verse18 = RenderedVerseRange(startVerse: 18)
        let passage = RenderedPassage(paragraphs: [
            RenderedParagraph(runs: [
                .verseLabel(displayText: verses16to17.displayText, verseRange: verses16to17),
                .text("Gamma text.", verseRange: verses16to17),
                .verseLabel(displayText: verse18.displayText, verseRange: verse18),
                .text("Delta text.", verseRange: verse18)
            ])
        ], footnotes: [])

        #expect(passage.listenSegments() == [
            ListenSegment(verseRange: verses16to17, text: "Gamma text."),
            ListenSegment(verseRange: verse18, text: "Delta text.")
        ])
    }

    /// A poetry verse whose lines are separate paragraphs is one segment, its lines joined with
    /// a space, so it is spoken in one call and outlined as one verse
    @Test func verseAcrossParagraphsIsOneSegment() {
        let passage = RenderedPassage(paragraphs: [
            RenderedParagraph(style: .quoteLine, runs: [
                .verseLabel(displayText: "1", verseRange: verse1),
                .text("Alpha line,", verseRange: verse1)
            ]),
            RenderedParagraph(style: .indentedLine, runs: [
                .text("beta line.", verseRange: verse1)
            ]),
            RenderedParagraph(style: .quoteLine, runs: [
                .verseLabel(displayText: "2", verseRange: verse2),
                .text("Gamma line.", verseRange: verse2)
            ])
        ], footnotes: [])

        #expect(passage.listenSegments() == [
            ListenSegment(verseRange: verse1, text: "Alpha line, beta line."),
            ListenSegment(verseRange: verse2, text: "Gamma line.")
        ])
    }
}
