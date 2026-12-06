//
//  PassageTextRenderer.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 7/5/26.
//

import Foundation
import SwiftUI

struct PassageTextRenderer {

    /// - Collapsed mode renders a single footnote marker at the end of the verse range
    /// - Inline mode renders footnote markers at their exact locations inside the verse
    /// - Hidden mode does not render footnote markers
    enum MarkerMode { case collapsed, inline, hidden }

    // MARK: Functions (Public)

    /// Build a Text view for a given set of RenderedPassageRuns
    ///
    /// Used by various application views for uniform passage rendering
    ///
    /// - Collapsed mode renders a single footnote marker at the end of the verse range
    /// - Inline mode renders footnote markers at their exact locations inside the verse
    /// - Hidden mode does not render footnote markers
    ///
    /// Each verse is rendered w/ customAttribute for use in highlight rendering later...
    /// see https://alexanderweiss.dev/blog/2024-06-24-using-textrenderer-to-create-highlighted-text
    static func text(for runs: [RenderedPassageRun],
                     readerTheme: ReaderThemeResolved,
                     dynamicTypeSize: DynamicTypeSize,
                     footnoteMarkerMode: MarkerMode,
                     produceLinkAttributes: Bool = true) -> Text {
        var result = Text(verbatim: "")

        // If mode.collapsed:
        // Track verse progress so we can append a single footnote marker at the end
        var accumulatingVerseRange: RenderedVerseRange?   // verse currently being built
        var verseHasFootnote = false

        // If mode.inline:
        // Running count of footnote markers emitted so far; drives the a/b/c label.
        // Not reset per verse so it matches a single continuous footnote list.
        var inlineFootnoteIndex = 0

        // Append footnote marker if current verse has a footnote
        func flushMarkerIfNeeded() {
            guard footnoteMarkerMode == .collapsed,
                  verseHasFootnote,
                  let verseRange = accumulatingVerseRange else { return }

            let text = styledVerseEndMarker(for: verseRange,
                                            readerTheme: readerTheme,
                                            dynamicTypeSize: dynamicTypeSize,
                                            useLinkAttribute: produceLinkAttributes)
            let marker = Text(text)
                .customAttribute(FootnoteMarkerAttribute(verseRange: verseRange))

            // '+' was deprecated in iOS 26.0:
            // Use string interpolation on `Text` instead: `Text("Hello \(name)")`
            result = Text("\(result)\(marker)")

            verseHasFootnote = false
        }

        // If prev verse just ended, append marker to end of old verse
        // + swap to new verse
        func beginVerseIfChanged(_ verseRange: RenderedVerseRange?) {
            if verseRange != accumulatingVerseRange {
                if footnoteMarkerMode == .collapsed {
                    flushMarkerIfNeeded()
                }

                accumulatingVerseRange = verseRange
            }
        }

        // Actual output loop
        for run in runs {
            switch run {
            case .text(let runText,
                       verseRange: let currentVerseRange):
                // If prev verse just ended, swap to new verse
                // + append marker to end of old verse
                beginVerseIfChanged(currentVerseRange)

                // append verse text immediately
                let text = styledText(runText,
                                      style: [],
                                      verseRange: currentVerseRange,
                                      readerTheme: readerTheme,
                                      dynamicTypeSize: dynamicTypeSize,
                                      useLinkAttribute: produceLinkAttributes)

                var segment = Text(text)

                if let currentVerseRange {
                    segment = segment
                        .customAttribute(VerseNumberAttribute(number: currentVerseRange.startVerse))
                }

                result = Text("\(result)\(segment)")

            case .styledText(let runText,
                             style: let style,
                             verseRange: let currentVerseRange):
                // If prev verse just ended, swap to new verse
                // + append marker to end of old verse
                beginVerseIfChanged(currentVerseRange)

                // append styled verse text immediately
                let text = styledText(runText,
                                      style: style,
                                      verseRange: currentVerseRange,
                                      readerTheme: readerTheme,
                                      dynamicTypeSize: dynamicTypeSize,
                                      useLinkAttribute: produceLinkAttributes)

                var segment = Text(text)

                if let currentVerseRange {
                    segment = segment
                        .customAttribute(VerseNumberAttribute(number: currentVerseRange.startVerse))
                }

                result = Text("\(result)\(segment)")

            case .verseLabel(displayText: let displayText,
                             verseRange: let currentVerseRange):
                // If prev verse just ended, swap to new verse
                // + append marker to end of old verse
                beginVerseIfChanged(currentVerseRange)

                // append verse label immediately
                let label = styledVerseLabel(displayText: displayText,
                                             verseRange: currentVerseRange,
                                             readerTheme: readerTheme,
                                             dynamicTypeSize: dynamicTypeSize,
                                             useLinkAttribute: produceLinkAttributes)

                var segment = Text(label)

                if let currentVerseRange {
                    segment = segment
                        .customAttribute(VerseLabelAttribute(number: currentVerseRange.startVerse))
                }

                result = Text("\(result)\(segment)")

            case .footnoteMarker(_,
                                 verseRange: let currentVerseRange):
                switch footnoteMarkerMode {
                case .collapsed:
                    // don't append right now;
                    // just set a marker that the current verse has footnote(s)
                    verseHasFootnote = true
                case .inline:
                    // If prev verse just ended, swap to new verse
                    beginVerseIfChanged(currentVerseRange)

                    // append a lettered footnote marker (a, b, c...) at this exact spot
                    let marker = styledInlineMarker(index: inlineFootnoteIndex,
                                                    readerTheme: readerTheme,
                                                    dynamicTypeSize: dynamicTypeSize)
                    inlineFootnoteIndex += 1

                    result = Text("\(result)\(marker)")
                case .hidden:
                    break
                }
            }
        }

        // final call for footnotes
        flushMarkerIfNeeded()

        // we're done!
        return result
    }

    /// Leading indent for a paragraph style (inline/block quote styles)
    static func leadingPadding(for style: RenderedParagraphStyle) -> CGFloat {
        switch style {
        case .paragraph:
            return 0
        case .quoteLine:
            return 18
        case .indentedLine:
            return 36
        }
    }

    /// Map zero-based footnote index within a verse to its display label (a, b, c...)
    ///
    /// Shared so inline markers and the footnote list below always use identical labels
    static func footnoteSymbol(for index: Int) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz")
        return String(alphabet[index % alphabet.count])
    }

    // MARK: Functions (Private)

    private static func styledText(_ text: String,
                                   style: RenderedPassageTextStyle,
                                   verseRange: RenderedVerseRange?,
                                   readerTheme: ReaderThemeResolved,
                                   dynamicTypeSize: DynamicTypeSize,
                                   useLinkAttribute: Bool = false) -> AttributedString {
        // spacing first; the attributes below cover the whole string and keep each run's tracking
        var result = spacedText("\(text)\(trailingSeparator(after: text))",
                                characterSpacing: readerTheme.characterSpacing(dynamicTypeSize: dynamicTypeSize),
                                wordSpacing: readerTheme.wordSpacing(dynamicTypeSize: dynamicTypeSize))

        // Explicit color so neither link styling nor a containing Button's tint
        // recolors Scripture text
        result.foregroundColor = readerTheme.primaryTextColor

        // Tap link (adds support for verse selection via tap action)
        if useLinkAttribute,
           let verseRange {
            var url = "swiftbible://verse?sv=\(verseRange.startVerse)"
            if let endVerse = verseRange.endVerse {
                url.append("&ev=\(endVerse)")
            }
            result.link = URL(string: url)
        }

        // Support for italic, words of Jesus, divine name styling from YouVersion API
        if style.contains(.italic) {
            result.inlinePresentationIntent = .emphasized
        }

        if style.contains(.wordsOfJesus) {
            result.foregroundColor = .red
        }

        if style.contains(.divineName) {
            result.font = readerTheme.divineNameFont
        }

        if style.contains(.title) {
            result.font = readerTheme.titleFont
        }

        return result
    }

    /// Scripture text with letter spacing on every character and extra word spacing on spaces
    ///
    /// Both are `tracking` attributes on the text itself. A `.tracking(_:)` view modifier would
    /// replace per-character spacing instead of adding to it, so word spacing would be lost.
    /// SwiftUI has no word spacing modifier, so spaces get letter + word spacing.
    /// Verse labels and markers don't use this, so their numbers stay next to their verses.
    static func spacedText(_ text: String,
                           characterSpacing: CGFloat,
                           wordSpacing: CGFloat) -> AttributedString {
        guard characterSpacing > 0 || wordSpacing > 0 else {
            return AttributedString(text)
        }

        var space = AttributedString(" ")
        space.tracking = characterSpacing + wordSpacing

        // join the words back together with spaced-out spaces (empty parts keep repeated spaces)
        var result = AttributedString()
        for (offset, word) in text.split(separator: " ", omittingEmptySubsequences: false).enumerated() {
            if offset > 0 {
                result.append(space)
            }

            var wordText = AttributedString(String(word))
            if characterSpacing > 0 {
                wordText.tracking = characterSpacing
            }
            result.append(wordText)
        }
        return result
    }

    /// Append space if previous character was a hyphen or curled endquote
    nonisolated static func trailingSeparator(after text: String) -> String {
        guard let lastCharacter = text.last else {
            return ""
        }

        return "—“‘".contains(lastCharacter) ? "" : " "
    }

    /// Generate a verse label
    private static func styledVerseLabel(displayText: String,
                                         verseRange: RenderedVerseRange?,
                                         readerTheme: ReaderThemeResolved,
                                         dynamicTypeSize: DynamicTypeSize,
                                         useLinkAttribute: Bool = false) -> AttributedString {
        var result = AttributedString("\(displayText) ")
        result.baselineOffset = readerTheme.markerBaselineOffset(dynamicTypeSize: dynamicTypeSize)
        result.font = readerTheme.verseLabelFont
        // Explicit color so link styling doesn't recolor the label
        result.foregroundColor = readerTheme.secondaryTextColor

        // Tap link (adds support for opening a verse's note/tags via tap action)
        if useLinkAttribute,
           let verseRange {
            var url = "swiftbible://label?sv=\(verseRange.startVerse)"
            if let endVerse = verseRange.endVerse {
                url.append("&ev=\(endVerse)")
            }
            result.link = URL(string: url)
        }

        return result
    }

    /// Generate an inline footnote marker for a given verseRange
    private static func styledInlineMarker(index: Int,
                                           readerTheme: ReaderThemeResolved,
                                           dynamicTypeSize: DynamicTypeSize) -> AttributedString {
        var result = AttributedString("\(footnoteSymbol(for: index)) ")
        result.baselineOffset = readerTheme.markerBaselineOffset(dynamicTypeSize: dynamicTypeSize)
        result.font = readerTheme.markerFont
        result.foregroundColor = .accentColor

        return result
    }

    /// Generate an end footnote marker for a given verseRange
    private static func styledVerseEndMarker(for verseRange: RenderedVerseRange,
                                             readerTheme: ReaderThemeResolved,
                                             dynamicTypeSize: DynamicTypeSize,
                                             useLinkAttribute: Bool = true) -> AttributedString {
        var result = AttributedString("† ")
        result.baselineOffset = readerTheme.markerBaselineOffset(dynamicTypeSize: dynamicTypeSize)
        result.font = readerTheme.markerFont
        result.foregroundColor = .accentColor

        // Tap link (adds support for opening ReaderPassageFootnoteSheetView via tap action)
        guard useLinkAttribute else {
            return result
        }

        var url = "swiftbible://footnote?sv=\(verseRange.startVerse)"
        if let endVerse = verseRange.endVerse {
            url.append("&ev=\(endVerse)")
        }
        result.link = URL(string: url)

        return result
    }
}
