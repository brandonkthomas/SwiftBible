//
//  UITestFixtures.swift
//  SwiftBible
//

#if DEBUG
import Foundation

/// Bible content and library for the DEBUG-only `-uiTestFixtures` launch argument (see `AppEnvironment`),
/// used by `ReaderRegressionUITests`. Fixture mode makes no YouVersion or Crossway requests.
///
/// - Genesis 1 (NIV 1234): 3 paragraphs, "Line N of the first fixture chapter."
/// - Genesis 2 (NIV 1234): 64 poetry paragraphs, "Line N of the long fixture chapter.",
///   with a footnote on verse 3
/// - Library: one yellow highlight on Genesis 2:60
enum UITestFixtures {

    // MARK: Properties

    static let books: [Book] = [
        Book(id: "GEN",
             code: "GEN",
             displayName: "Genesis",
             canon: .oldTestament,
             chapters: [chapter(1, verseCount: genesisOneVerseCount),
                        chapter(2, verseCount: genesisTwoVerseCount)])
    ]

    static let passages: [FakeBibleRepository.PassageFixture] = [
        FakeBibleRepository.PassageFixture(translationID: translationID,
                                           passage: Passage(id: "GEN.1",
                                                            reference: "Genesis 1",
                                                            htmlContent: genesisOneHTML)),
        FakeBibleRepository.PassageFixture(translationID: translationID,
                                           passage: Passage(id: "GEN.2",
                                                            reference: "Genesis 2",
                                                            htmlContent: genesisTwoHTML))
    ]

    static let annotations: [VerseAnnotation] = [
        VerseAnnotation(id: UUID(uuidString: "6E1F3A52-6C0B-4D8E-9A51-2B7C0F4D9E60")!,
                        translationID: translationID,
                        bookCode: "GEN",
                        chapter: 2,
                        startVerse: 60,
                        endVerse: nil,
                        content: .highlight(.yellow),
                        createdAt: Date(timeIntervalSinceReferenceDate: 816616800))
    ]

    // MARK: Properties (Private)

    /// NIV in `FakeBibleRepository.defaultTranslations`, the Reader's default translation
    private static let translationID: Translation.ID = 1234
    private static let genesisOneVerseCount = 3
    private static let genesisTwoVerseCount = 64

    private static var genesisOneHTML: String {
        let paragraphs = (1...genesisOneVerseCount).map { verse in
            """
            <div class="p"><span class="yv-v" v="\(verse)"></span><span class="yv-vlbl">\(verse)</span>Line \(verse) of the first fixture chapter.</div>
            """
        }
        return "<div>\n\(paragraphs.joined(separator: "\n"))\n</div>"
    }

    private static var genesisTwoHTML: String {
        let paragraphs = (1...genesisTwoVerseCount).map { verse in
            let footnote = verse == 3
                ? #"<span class="yv-n f"><span class="fr">2:3</span><span class="ft">Fixture footnote for verse three.</span></span>"#
                : ""
            return """
            <div class="q1"><span class="yv-v" v="\(verse)"></span><span class="yv-vlbl">\(verse)</span>Line \(verse) of the long fixture chapter.\(footnote)</div>
            """
        }
        return "<div>\n\(paragraphs.joined(separator: "\n"))\n</div>"
    }

    // MARK: Functions (Private)

    private static func chapter(_ number: Int, verseCount: Int) -> Chapter {
        let chapterID = "GEN.\(number)"
        return Chapter(id: chapterID,
                       number: number,
                       bookID: "GEN",
                       displayName: "\(number)",
                       verses: (1...verseCount).map { verse in
                           Verse(id: "\(chapterID).\(verse)",
                                 number: verse,
                                 chapterID: chapterID,
                                 bookID: "GEN",
                                 displayName: "\(verse)")
                       })
    }
}
#endif
