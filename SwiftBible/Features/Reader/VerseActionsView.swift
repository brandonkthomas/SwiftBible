//
//  VerseActionsView.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 7/5/26.
//

import SwiftPlatter
import SwiftUI
import TipKit

struct VerseActionsView: View {

    // MARK: Properties (Presentations)

    // Both are owned and presented by ContentView
    // The platter swaps this view out while collapsing, so sheet/popover attached here would be
    //   dismissed with it

    /// AnnotationEditor session:
    /// if nil, nothing selected;
    /// if non-nil, ContentView opens AnnotationEditorSheetView
    @Binding var annotationEditor: AnnotationEditor?

    /// Is the highlight color popover showing? Presented by ContentView
    @Binding var isHighlightPopoverPresented: Bool

    /// Pen button's frame in global coordinates; ContentView hangs the highlight popover from it
    @Binding var highlightButtonFrame: CGRect?

    /// In the platter's collapsed row, beside the tab icon?
    let isCompact: Bool

    // MARK: Properties (Private)

    /// Read appEnvironment.readerStore environment value from current view environment
    ///
    /// Don't need "\." here because this is a type-based lookup for an observable instance
    /// placed into the environment: .environment(readerStore))
    @Environment(ReaderStore.self) private var readerStore: ReaderStore

    /// What's our current configured theme?
    @Environment(\.readerTheme) private var readerTheme

    /// Used for Liquid Glass effects in highlight popover
    @Namespace private var highlightColorPopoverNamespace

    // MARK: Properties (Private, Dynamic Type)

    // The platter row's height is fixed, so these stop growing at the largest standard size;
    // each control shows the Large Content Viewer instead (long press)

    private static let actionSymbolBaseSize: CGFloat = 20
    private static let eraserSymbolBaseSize: CGFloat = 22
    private static let penSymbolBaseSize: CGFloat = 26
    private static let labelFontBaseSize: CGFloat = 14

    @ScaledMetric(relativeTo: .body) private var scaledActionSymbolSize = VerseActionsView.actionSymbolBaseSize
    @ScaledMetric(relativeTo: .body) private var scaledEraserSymbolSize = VerseActionsView.eraserSymbolBaseSize
    @ScaledMetric(relativeTo: .body) private var scaledPenSymbolSize = VerseActionsView.penSymbolBaseSize
    @ScaledMetric(relativeTo: .body) private var scaledLabelFontSize = VerseActionsView.labelFontBaseSize

    /// Action button symbol size
    private var actionSymbolSize: CGFloat {
        ScaledMetricLimit.capped(scaledActionSymbolSize, base: Self.actionSymbolBaseSize)
    }

    /// Highlight action symbol size (eraser)
    private var eraserSymbolSize: CGFloat {
        ScaledMetricLimit.capped(scaledEraserSymbolSize, base: Self.eraserSymbolBaseSize)
    }

    /// Highlight action symbol size (pen)
    private var penSymbolSize: CGFloat {
        ScaledMetricLimit.capped(scaledPenSymbolSize, base: Self.penSymbolBaseSize)
    }

    /// Chapter/verse label font size
    private var labelFontSize: CGFloat {
        ScaledMetricLimit.capped(scaledLabelFontSize, base: Self.labelFontBaseSize)
    }

    // MARK: Properties (Private, State)

    /// Eraser state as of the last live selection; only displayed while there is no selection
    /// (the deselect closing animation), so the icon doesn't flash on the way out
    @State private var lastSelectionShowedEraser: Bool = false

    /// Live store value while a selection exists; remembered value while deselecting
    ///
    /// Reading the store directly means a reused view (quick reselect during the removal
    /// transition, where .onAppear/.onChange may not fire) can't show a stale icon
    private var showEraser: Bool {
        guard readerStore.selectedVerses != nil else {
            return lastSelectionShowedEraser
        }
        return readerStore.selectionContainsHighlight
    }

    private var chapterAndVersesLabel: String {
        guard let selectedChapter = readerStore.selectedChapter,
              let selectedVerses = readerStore.selectedVerses else {
            return ""
        }
        let endText = selectedVerses.upperBound == selectedVerses.lowerBound
            ? ""
            : "-\(selectedVerses.upperBound)"

        return "\(selectedChapter.number):\(selectedVerses.lowerBound)\(endText)"
    }

    /// Used for Share action
    private var shareSelectedRangeAndTranslationLabel: String {
        guard let selectedBook = readerStore.selectedBook else {
            return chapterAndVersesLabel
        }
        let translation = readerStore.selectedTranslation?.abbreviation
        let translationResolved = translation == nil ? "" : " (\(translation!))"
        return "\(selectedBook.displayName) \(chapterAndVersesLabel)\(translationResolved)"
    }

    /// Used for Share action
    private var shareText: String {
        guard let selectedRangeText = readerStore.selectedVersesText else {
            return ""
        }
        let header = shareSelectedRangeAndTranslationLabel
        return "\(header)\n\(selectedRangeText)"
    }

    // MARK: Views

    /// Platter row for Reader view
    ///
    /// Expanded:   \[  X  1:1-3 Selected      Pen  Bookmark  Share  \]
    /// Collapsed:   \[  X  1:1-3      Pen  Bookmark  Share  \]
    var body: some View {
        HStack(spacing: isCompact ? 12 : 15) {
            // Deselect
            Button(action: {
                // applies to all views observing this property;
                // so verse highlights, platter row, etc
                withAnimation(.snappy(duration: 0.35)) {
                    readerStore.selectedVerses = nil
                }
            }) {
                Image(systemName: "xmark")
                    .font(.system(size: actionSymbolSize,
                                  weight: .bold))
            }
            .accessibilityLabel("Deselect Verses")
            .accessibilityShowsLargeContentViewer()
            .platterMatched(id: "verse.deselect")

            // Label
            HStack(spacing: 4) {
                if !isCompact,
                   let selectedBook = readerStore.selectedBook {
                    Text(selectedBook.displayName)
                        .lineLimit(1)
                }

                Text(chapterAndVersesLabel)
                    .fixedSize(horizontal: true, vertical: false)
                    .contentTransition(.numericText())
            }
            .platterMatched(id: "verse.label")

            Spacer(minLength: 0)

            // Highlight
            highlightAction()
                .platterMatched(id: "verse.highlight")

            // Tags/Note
            Button(action: {
                // build an instance + assign it so ContentView's .sheet(item:) opens the editor
                annotationEditor = readerStore.makeAnnotationEditor()
                VerseActionsTip().invalidate(reason: .actionPerformed)
            }) {
                Image(systemName: "bookmark.fill")
                    .font(.system(size: actionSymbolSize))
            }
            .accessibilityLabel("Notes and Tags") // opens the editor; the icon alone reads as "Bookmark"
            .accessibilityShowsLargeContentViewer()
            .platterMatched(id: "verse.notes")

            // Share
            ShareLink(item: "",
                      subject: Text(shareSelectedRangeAndTranslationLabel),
                      message: Text(shareText)) { // will never be nil
                Label("Share", systemImage: "square.and.arrow.up.fill")
                    .font(.system(size: actionSymbolSize))
                    .labelStyle(.iconOnly)
            }
            .accessibilityShowsLargeContentViewer()
            .platterMatched(id: "verse.share")
        }
        // default style would tint the icons with the accent color
        .buttonStyle(.plain)
        // font, color
        .font(readerTheme.font(fixedSize: labelFontSize, weight: .medium))
        .foregroundStyle(.primary)
        // frame, padding, bounding
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.leading, isCompact ? 10 : 16)
        .padding(.trailing, 16)
        .contentShape(Rectangle())
        // Remember the eraser state while a selection exists (NOT on deselect) so the
        // closing animation keeps the previous icon
        // Both values are observed: either can change without the other
        .onAppear {
            rememberEraserState()
        }
        .onChange(of: readerStore.selectedVerses) {
            // ContentView closes the highlight popover when the selection changes
            rememberEraserState()
        }
        .onChange(of: readerStore.selectionContainsHighlight) {
            rememberEraserState()
        }
    }

    /// Highlight action item (pen/eraser; compact pen popover)
    private func highlightAction() -> some View {
        Button(action: {
            if showEraser {
                withAnimation(.snappy(duration: 0.35)) {
                    readerStore.deleteHighlights()
                }
            } else {
                isHighlightPopoverPresented = true
            }

            VerseActionsTip().invalidate(reason: .actionPerformed)
        }) {
            // highlighter symbol doesnt have fill style :(
            let symbolName = showEraser
                ? "eraser.line.dashed.fill"
                : "pencil.line"
            let symbolSize = showEraser ? eraserSymbolSize : penSymbolSize
            Image(systemName: symbolName)
                .font(.system(size: symbolSize))
                .symbolRenderingMode(.palette)
                .foregroundStyle(.primary, .gray)
                // allow transition between image states
                .contentTransition(.symbolEffect(.replace.offUp.byLayer, options: .nonRepeating))
        }
        .accessibilityLabel(showEraser ? Text("Remove Highlight") : Text("Highlight"))
        .accessibilityShowsLargeContentViewer()
        // hand the pen's frame to ContentView which hangs highlight popover from it
        .onGeometryChange(for: CGRect.self) { proxy in
            proxy.frame(in: .global)
        } action: { frame in
            highlightButtonFrame = frame
        }
    }

    // MARK: Functions (Private)

    /// Store the current eraser state for use during the deselect animation (ignored when deselected)
    private func rememberEraserState() {
        guard readerStore.selectedVerses != nil else {
            return
        }
        lastSelectionShowedEraser = readerStore.selectionContainsHighlight
    }
}

#Preview("ContentView: Ready") {
    ContentView()
        .previewEnvironment()
}
