//
//  AOLabChapterResponse.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-31.
//

/// The fields SwiftBible uses from https://bible.helloao.org/api/{translation}/{book}/{chapter}.json
///
/// See https://bible.helloao.org/docs/reference/
nonisolated struct AOLabChapterResponse: Decodable {

    let chapter: Chapter

    nonisolated struct Chapter: Decodable {
        let number: Int
        let content: [Block]
        let footnotes: [Note]
    }

    /// One entry of a chapter's `content`, in reading order
    nonisolated enum Block: Decodable {
        case verse(number: Int, content: [Inline])
        /// Psalm title ("A Psalm of David.")
        case hebrewSubtitle([Inline])
        /// Paragraph or stanza break
        case lineBreak
        /// Section heading, or a type added to the API later
        case other

        private enum CodingKeys: String, CodingKey {
            case type, number, content
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)

            switch try container.decode(String.self, forKey: .type) {
            case "verse":
                self = .verse(number: try container.decode(Int.self, forKey: .number),
                              content: try container.decode([Inline].self, forKey: .content))
            case "hebrew_subtitle":
                self = .hebrewSubtitle(try container.decode([Inline].self, forKey: .content))
            case "line_break":
                self = .lineBreak
            default:
                self = .other
            }
        }
    }

    /// One piece of a verse
    nonisolated enum Inline: Decodable {
        case text(String, isWordsOfJesus: Bool)
        case footnote(noteID: Int)
        case lineBreak
        case other

        private enum CodingKeys: String, CodingKey {
            case text, wordsOfJesus, noteId, lineBreak
        }

        init(from decoder: any Decoder) throws {
            if let plainText = try? decoder.singleValueContainer().decode(String.self) {
                self = .text(plainText, isWordsOfJesus: false)
                return
            }

            let container = try decoder.container(keyedBy: CodingKeys.self)

            if let text = try container.decodeIfPresent(String.self, forKey: .text) {
                let isWordsOfJesus = try container.decodeIfPresent(Bool.self, forKey: .wordsOfJesus)
                self = .text(text, isWordsOfJesus: isWordsOfJesus ?? false)
            } else if let noteID = try container.decodeIfPresent(Int.self, forKey: .noteId) {
                self = .footnote(noteID: noteID)
            } else if container.contains(.lineBreak) {
                self = .lineBreak
            } else {
                self = .other
            }
        }
    }

    nonisolated struct Note: Decodable {
        let noteId: Int
        /// Starts with own reference i.e. "1.6 firmament: Heb. expansion"
        let text: String
    }
}
