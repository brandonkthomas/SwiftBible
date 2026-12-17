//
//  ListenSegment.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-11-26.
//

import Foundation
import OSLog

// MARK: - Listen Mode Segments

/// Information about an individual audio track segment in the entire audio track
nonisolated struct ListenSegment: Equatable {
    /// if nil, this is a title/heading range only
    let verseRange: RenderedVerseRange?
    let text: String
}

// MARK: Passage Segments

nonisolated extension RenderedPassage {

    private static let logger = Logger(subsystem: "SwiftBible", category: "RenderedPassage")

    /// Split the passage into spoken segments in reading order
    ///
    /// - Consecutive text runs sharing a verse range = one segment (disregard paragraph breaks)
    /// - Titles are own segments
    /// - Spacing matches `ReaderStore.selectedVersesText`
    func listenSegments() -> [ListenSegment] {
        var segments: [ListenSegment] = []
        var currentVerseRange: RenderedVerseRange?
        var currentText = ""
        var hasCurrentSegment = false

        func finishSegment() {
            let trimmed = currentText
                .trimmingCharacters(in: .whitespacesAndNewlines)
                // fix model reading hyphen pause-breaks as two-word pairs i.e. "the darkness–as I saw it– ..."
                .replacingOccurrences(of: "—", with: "; ")
//            Self.logger.debug("\(trimmed)")
            if hasCurrentSegment, !trimmed.isEmpty {
                segments.append(ListenSegment(verseRange: currentVerseRange, text: trimmed))
            }
            currentText = ""
            hasCurrentSegment = false
        }

        func appendSpaceIfNeeded() {
            if let last = currentText.last, !last.isWhitespace {
                currentText += " "
            }
        }

        for paragraph in paragraphs {
            let isTitleParagraph = paragraph.runs.contains { run in
                if case .styledText(_, let style, _) = run {
                    return style.contains(.title)
                }
                return false
            }

            if isTitleParagraph {
                finishSegment()
            } else {
                // Lines of one verse split across paragraphs are joined with a space
                appendSpaceIfNeeded()
            }

            for run in paragraph.runs {
                switch run {
                case .text(let runText, let verseRange), .styledText(let runText, _, let verseRange):
                    if !isTitleParagraph, hasCurrentSegment, verseRange != currentVerseRange {
                        finishSegment()
                    }
                    if !hasCurrentSegment {
                        currentVerseRange = isTitleParagraph ? nil : verseRange
                        hasCurrentSegment = true
                    }
                    // Parsed runs are trimmed; match the renderer's spacing between runs
                    currentText += runText + PassageTextRenderer.trailingSeparator(after: runText)
                case .verseLabel:
                    // Label supplies a space when the prior run didn't (i.e. ends in “)
                    appendSpaceIfNeeded()
                case .footnoteMarker:
                    break
                }
            }

            if isTitleParagraph {
                finishSegment()
            }
        }

        finishSegment()
        return segments
    }
}
