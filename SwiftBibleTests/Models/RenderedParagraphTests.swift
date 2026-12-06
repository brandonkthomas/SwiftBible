//
//  RenderedParagraphTests.swift
//  SwiftBibleTests
//

import Testing
@testable import SwiftBible

/// verseSpan decides which paragraphs a verse tap redraws (ReaderPassageView); a wrong span
/// leaves stale highlights or redraws every paragraph again (the Micah 1 lag)
struct RenderedParagraphTests {

    /// The span runs from the paragraph's first verse to its last
    @Test func verseSpanCoversFirstToLastVerse() {
        let paragraph = RenderedParagraph(runs: [
            .verseLabel(displayText: "3", verseRange: RenderedVerseRange(startVerse: 3)),
            .text("Verse three", verseRange: RenderedVerseRange(startVerse: 3)),
            .text("Verse four", verseRange: RenderedVerseRange(startVerse: 4)),
            .text("Verse five", verseRange: RenderedVerseRange(startVerse: 5))
        ])

        #expect(paragraph.verseSpan == 3...5)
    }

    /// A combined "16-17" run counts through its end verse
    @Test func verseSpanIncludesEndOfCombinedVerseRange() {
        let paragraph = RenderedParagraph(runs: [
            .text("Verse fifteen", verseRange: RenderedVerseRange(startVerse: 15)),
            .text("Verses sixteen and seventeen", verseRange: RenderedVerseRange(startVerse: 16, endVerse: 17))
        ])

        #expect(paragraph.verseSpan == 15...17)
    }

    /// A heading has no verses, so no selection can touch it
    @Test func verseSpanIsNilWithoutVerses() {
        let heading = RenderedParagraph(runs: [
            .styledText("A Heading", style: .title, verseRange: nil)
        ])

        #expect(heading.verseSpan == nil)
    }
}
