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
///
/// Add `-libraryCardCount 2000` for scroll performance tests: that many more Saved cards (highlights,
/// notes, and tags), spread over 150 generated Psalms chapters
enum UITestFixtures {

    // MARK: Properties

    static let books: [Book] = [genesis] + (extraCardCount > 0 ? [psalms] : [])

    private static let genesis =
        Book(id: "GEN",
             code: "GEN",
             displayName: "Genesis",
             canon: .oldTestament,
             chapters: [chapter(1, verseCount: genesisOneVerseCount),
                        chapter(2, verseCount: genesisTwoVerseCount)])

    static let passages: [FakeBibleRepository.PassageFixture] = [
        FakeBibleRepository.PassageFixture(translationID: translationID,
                                           passage: Passage(id: "GEN.1",
                                                            reference: "Genesis 1",
                                                            htmlContent: genesisOneHTML)),
        FakeBibleRepository.PassageFixture(translationID: translationID,
                                           passage: Passage(id: "GEN.2",
                                                            reference: "Genesis 2",
                                                            htmlContent: genesisTwoHTML))
    ] + (extraCardCount > 0 ? psalmPassages : [])

    static let annotations: [VerseAnnotation] = [
        VerseAnnotation(id: UUID(uuidString: "6E1F3A52-6C0B-4D8E-9A51-2B7C0F4D9E60")!,
                        translationID: translationID,
                        bookCode: "GEN",
                        chapter: 2,
                        startVerse: 60,
                        endVerse: nil,
                        content: .highlight(.yellow),
                        createdAt: Date(timeIntervalSinceReferenceDate: 816616800))
    ] + extraAnnotations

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

    // MARK: Properties (Private, Large Library)

    /// `-libraryCardCount 2000`; 0 when not provided
    private static let extraCardCount = UserDefaults.standard.integer(forKey: "libraryCardCount")
    private static let psalmCount = 150
    private static let psalmVerseCount = 30

    private static let psalms =
        Book(id: "PSA",
             code: "PSA",
             displayName: "Psalms",
             canon: .oldTestament,
             chapters: (1...psalmCount).map { chapter($0, verseCount: psalmVerseCount, bookCode: "PSA") })

    private static var psalmPassages: [FakeBibleRepository.PassageFixture] {
        (1...psalmCount).map { number in
            let verses = (1...psalmVerseCount).map { verse in
                """
                <span class="yv-v" v="\(verse)"></span><span class="yv-vlbl">\(verse)</span>Verse \(verse) of generated \
                psalm \(number), long enough to wrap onto a second line of the card like real scripture does.
                """
            }
            // 5 verses per paragraph
            let paragraphs = stride(from: 0, to: verses.count, by: 5).map { start in
                "<div class=\"p\">\(verses[start..<min(start + 5, verses.count)].joined(separator: " "))</div>"
            }
            return FakeBibleRepository.PassageFixture(
                translationID: translationID,
                passage: Passage(id: "PSA.\(number)",
                                 reference: "Psalms \(number)",
                                 htmlContent: "<div>\(paragraphs.joined())</div>"))
        }
    }

    /// Newest first: each card is in a different chapter than the one before it
    private static var extraAnnotations: [VerseAnnotation] {
        let colors = VerseAnnotationHighlightColor.allCases
        let tags = ["Prayer", "Creation", "Hope", "Study", "Memorize", "Comfort"]

        return (0..<extraCardCount).map { index in
            let content: AnnotationContent = switch index % 3 {
            case 0: .highlight(colors[index / 3 % colors.count])
            case 1: .note("Generated note \(index), about as long as a short thought on a passage.")
            default: .tags([tags[index % tags.count], tags[(index + 1) % tags.count], tags[(index + 3) % tags.count]])
            }
            let startVerse = 1 + index % (psalmVerseCount - 4)
            return VerseAnnotation(id: UUID(),
                                   translationID: translationID,
                                   bookCode: "PSA",
                                   chapter: 1 + index % psalmCount,
                                   startVerse: startVerse,
                                   endVerse: startVerse + index % 4,
                                   content: content,
                                   createdAt: Date(timeIntervalSinceReferenceDate: 816_600_000 - Double(index) * 60))
        }
    }

    // MARK: Functions (Private)

    private static func chapter(_ number: Int, verseCount: Int, bookCode: String = "GEN") -> Chapter {
        let chapterID = "\(bookCode).\(number)"
        return Chapter(id: chapterID,
                       number: number,
                       bookID: bookCode,
                       displayName: "\(number)",
                       verses: (1...verseCount).map { verse in
                           Verse(id: "\(chapterID).\(verse)",
                                 number: verse,
                                 chapterID: chapterID,
                                 bookID: bookCode,
                                 displayName: "\(verse)")
                       })
    }
}
#endif
