//
//  ReaderPassageView.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 6/27/26.
//

import OSLog
import SwiftUI
import TipKit

/// Main scrollview for text; only called once we've validated all other states
struct ReaderPassageView: View {

    // MARK: Properties

    /// Entire pre-rendered passage that we need to display
    /// Contains all paragraphs (text/labels/footnote markers) & actual footnote content
    var renderedPassage: RenderedPassage

    // MARK: Properties (System Env, Private)

    /// What is the system Dynamic Type setting?
    @Environment(\.dynamicTypeSize) private var systemDynamicTypeSize

    /// What's our current configured theme?
    @Environment(\.readerTheme) private var readerTheme

    // MARK: Properties (Proj Env, Private)

    /// Read appEnvironment.readerStore environment value from current view environment
    ///
    /// Don't need "\." here because this is a type-based lookup for an observable instance
    /// placed into the environment: .environment(readerStore))
    @Environment(ReaderStore.self) private var readerStore: ReaderStore

    /// Read appEnvironment.listenStore environment value from current view environment
    @Environment(ListenStore.self) private var listenStore: ListenStore

    /// Read appEnvironment.preferencesStore environment value from current view environment
    @Environment(PreferencesStore.self) private var preferencesStore: PreferencesStore

    /// Read appEnvironment.bibleCatalogStore environment value from current view environment
    ///
    /// Required for AnnotationEditorSheetView
    @Environment(BibleCatalogStore.self) private var bibleCatalogStore: BibleCatalogStore

    // MARK: Properties (Annotations, Private)

    /// AnnotationEditor session for a tapped verse label indicator;
    /// when set, AnnotationEditorSheetView will open
    @State private var annotationEditor: AnnotationEditor?

    // MARK: Properties (Footnotes, Private)

    /// When set, ReaderPassageFootnoteSheetView will open
    @State private var selectedVerseRangeForFootnote: RenderedVerseRange?

    // MARK: Properties (Private)

    /// Line height from resolved Theme
    private var passageLineHeight: CGFloat {
        readerTheme.lineHeight(dynamicTypeSize: scriptureDynamicTypeSize)
    }

    /// Text size from resolved Theme
    private var scriptureDynamicTypeSize: DynamicTypeSize {
        readerTheme.scriptureDynamicTypeSize(for: systemDynamicTypeSize)
    }

    private static let logger = Logger(subsystem: "SwiftBible", category: "ReaderPassageView")

    // MARK: Properties (Verse Selection, Private)

    /// Used for reveal effects on verse highlight renders
    @State private var revealProgress: CGFloat = 0

    /// Used for fade-out effects on verse highlight renders
    @State private var fadeProgress: CGFloat = 1

    /// Used for tap animation calculation effects on verse highlight renders
    @State private var tapLocation: CGPoint?

    /// Used for tap animation calculation effects on verse highlight renders
    @State private var tappedParagraphIndex: Int?

    /// Keep track of which verses are already selected (so highlight add renderer can paint deltas)
    @State private var settledVerses: ClosedRange<Int>?

    /// Keep track of which verses are being actively selected (so highlight add renderer can paint deltas)
    @State private var revealingVerses: ClosedRange<Int>?

    /// Keep track of which verses are being deselected (so highlight remove renderer can paint deltas)
    @State private var fadingVerses: ClosedRange<Int>?

    // MARK: Properties (Listen Mode Outline, Private)

    /// Verses whose Listen Mode outline is fading in (mirrors listenStore.currentVerseRange)
    @State private var speakingVerses: ClosedRange<Int>?

    /// Verses whose Listen Mode outline is fading out
    @State private var fadingSpeakingVerses: ClosedRange<Int>?

    /// Cross-fade progress for the Listen Mode outline (0 = previous verses, 1 = current verses)
    @State private var speakingProgress: CGFloat = 1

    /// Have we manually interacted w/ the scrollview to cause Listen auto-scroll to be paused temporarily?
    @State private var listenAutoScrollPaused: Bool = false

    /// Action to take when resuming autoscroll
    @State private var listenAutoScrollResumeTask: Task<Void, Never>?

    // MARK: Views

    /// Reader view
    var body: some View {
        // TODO: add edge swipe custom animation for prev/next chapters
        // ScrollViewReader rather than .scrollPosition: user scrolling never writes view state
        //   so the paragraphs aren't rebuilt each time a new one reaches the top (laggy in Micah)
        ScrollViewReader { scrollProxy in
            ScrollView {
                // LazyVStack only renders components when they're visible BUT it makes scrollbar jumpy
                VStack {
                    Group {
                        let paragraphs = renderedPassage.paragraphs

                        // all integer indexes (0-based); stop before paragraphs.count
                        ForEach(0..<paragraphs.count, id: \.self) { paragraphIndex in
                            // Each paragraph only gets the selection state that touches its own verses;
                            //   untouched paragraphs get identical values on every tap, so SwiftUI skips
                            //   rebuilding/redrawing them (Micah 1 has 64 paragraphs)
                            let verseSpan = paragraphs[paragraphIndex].verseSpan
                            let revealing = Self.overlap(revealingVerses, with: verseSpan)
                            let fading = Self.overlap(fadingVerses, with: verseSpan)
                            let speaking = Self.overlap(speakingVerses, with: verseSpan)
                            let fadingSpeaking = Self.overlap(fadingSpeakingVerses, with: verseSpan)

                            ReaderPassageParagraphText(
                                paragraph: paragraphs[paragraphIndex],
                                readerTheme: readerTheme,
                                dynamicTypeSize: scriptureDynamicTypeSize,
                                settledVerses: Self.overlap(settledVerses, with: verseSpan),
                                revealingVerses: revealing,
                                fadingVerses: fading,
                                annotatedVerses: readerStore.passageVersesWithTextAnnotations,
                                activelySpeakingVerses: speaking,
                                fadingSpeakingVerses: fadingSpeaking,
                                // only the tapped paragraph gets an origin;
                                // others get fallback origin rect calculation
                                tapOrigin: revealing != nil && tappedParagraphIndex == paragraphIndex
                                    ? tapLocation
                                    : nil,
                                // constant unless this paragraph is animating, so the animation only
                                //   redraws the paragraphs it touches
                                progress: revealing != nil ? revealProgress : 1,
                                fadeProgress: fading != nil ? fadeProgress : 0,
                                // constant unless this paragraph's outline is cross-fading
                                speakingProgress: fadingSpeaking != nil || speaking != nil ? speakingProgress : 1,
                                persistedHighlights: readerStore.passageHighlightColors)
                                .equatable()
                                // the renderer's highlights are drawn only, so VoiceOver can't detect them
                                .accessibilityValue(highlightedVersesAccessibilityValue(for: paragraphs[paragraphIndex]))
                                // record tap gestures for use with VerseHighlightRenderer
                                .simultaneousGesture(SpatialTapGesture(coordinateSpace: .local)
                                    .onEnded {
                                        value in tapLocation = value.location
                                        tappedParagraphIndex = paragraphIndex
                                    }
                                )
                                // enlarged footnote marker tap areas, placed over the laid-out "†" runs;
                                // sits above the Text so it wins taps over the verse links underneath
                                .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                                    // SwiftUI reruns this on every scroll frame; the child view is
                                    //   skipped unless the text was laid out again
                                    GeometryReader { proxy in
                                        ReaderPassageParagraphOverlay(
                                            layouts: layouts.map(\.layout),
                                            origins: layouts.map { proxy[$0.origin] },
                                            size: proxy.size,
                                            selectedVerseRangeForFootnote: $selectedVerseRangeForFootnote)
                                            .equatable()
                                    }
                                }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineHeight(AttributedString.LineHeight.exact(points: passageLineHeight))
                    .font(readerTheme.scriptureFont)
                    .dynamicTypeSize(scriptureDynamicTypeSize)
                    // inset on L/R edges; spacing between paragraphs
                    .padding(EdgeInsets(top: 2,
                                        leading: CGFloat(readerTheme.marginPoints),
                                        bottom: 2,
                                        trailing: CGFloat(readerTheme.marginPoints)))
                }
                // the platter adds its own height below this
                .padding(.vertical, 24)
            }
            // Handle deselection animations/etc ONCE (applies to all callers across all views)
            .onChange(of: readerStore.selectedVerses) {
                if readerStore.selectedVerses == nil {
                    fadeOutVerses(currentlyHighlightedVerses)
                } else {
                    revealExternalSelection(scrollProxy: scrollProxy)
                }
            }
            // Listen Mode highlights/scrolling
            .onChange(of: listenStore.currentVerseRange, initial: true) { _, newRange in
                // Cross-fade the Listen Mode outline from the previous verses to the current ones
                crossFadeSpeakingVerses(to: newRange)

                // Also scroll the current view if needed
                // Only when playing & we're not selecting something
                //   & we haven't manually scrolled in the last 10 seconds
                if preferencesStore.listenAutoScroll == true,
                   listenStore.state == .playing,
                   readerStore.selectedVerses == nil,
                   !listenAutoScrollPaused,
                   let newVerse = newRange?.lowerBound {
                    withAnimation(.smooth(duration: 0.6)) {
                        scrollProxy.scrollTo(VerseMarkerID(verse: newVerse), anchor: .center)
                    }
                }
            }
            // prevent auto-scrollback for 10s after user manually interacts w/ the scrollview
            .onScrollPhaseChange { _, newPhase in
                guard preferencesStore.listenAutoScroll == true,
                      newPhase == .interacting else {
                    return
                }
                listenAutoScrollPaused = true

                // Restart the 10s countdown on every new interaction
                listenAutoScrollResumeTask?.cancel()
                listenAutoScrollResumeTask = Task {
                    Self.logger.debug("Listen Auto-Scroll sleeping for 10 seconds")
                    do {
                        try await Task.sleep(for: .seconds(10))
                    } catch {
                        return // cancelled by a newer interaction
                    }
                    Self.logger.debug("Listen Auto-Scroll resumed")
                    listenAutoScrollPaused = false
                }
            }
            .onDisappear {
                listenAutoScrollResumeTask?.cancel()
            }
            // passage view is rebuilt on every open, so this is the main path for external selections
            .onAppear {
                revealExternalSelection(scrollProxy: scrollProxy)
            }
        }
        // Bind footnote tap to set selectedVerse
        // Bind verse tap to selection/store/animations
        .environment(\.openURL, OpenURLAction { url in
            guard url.scheme == "swiftbible" else {
                return .systemAction // we dont want to handle anything else
            }

            // validation
            guard let components = URLComponents(string: url.absoluteString),
                  let queryItems = components.queryItems,
                  let startVerse = Int(queryItems.first(where: { $0.name == "sv" })?.value ?? "") else {
                return .discarded
            }

            // Footnote branch
            if url.host == "footnote" {
                let endVerse = Int(queryItems.first(where: { $0.name == "ev" })?.value ?? "")

                // setting this will open ReaderPassageFootnoteSheetView using the .sheet
                // modifier below
                selectedVerseRangeForFootnote = RenderedVerseRange(startVerse: startVerse,
                                                                   endVerse: endVerse)

                return .handled // we dealt with it; don't open a browser

            // Verse branch
            } else if url.host == "verse" {
                // calculate selection delta, update store selection state, do animation
                handleVerseSelection(components: components,
                                     queryItems: queryItems,
                                     startVerse: startVerse)

                return .handled // we dealt with it; don't open a browser

            // Verse label branch
            } else if url.host == "label" {
                if readerStore.passageVersesWithTextAnnotations.contains(startVerse) {
                    // clear selection so the verse actions bar isn't showing behind the sheet
                    withAnimation(.snappy(duration: 0.35)) {
                        readerStore.selectedVerses = nil
                    }

                    // setting this will open AnnotationEditorSheetView using the .sheet
                    // modifier below
                    annotationEditor = readerStore.makeAnnotationEditor(forAnnotatedVerse: startVerse)
                } else {
                    // unannotated label behaves like tapping its verse text
                    handleVerseSelection(components: components,
                                         queryItems: queryItems,
                                         startVerse: startVerse)
                }

                return .handled // we dealt with it; don't open a browser

            // All other items: we don't need to handle; exit
            } else {
                return .discarded
            }
        })
        // Open ReaderPassageFootnoteSheetView when our OpenURLAction handler sets selectedVerse
        .sheet(item: $selectedVerseRangeForFootnote) { verse in
            ReaderPassageFootnoteSheetView(verseRange: verse,
                                           passage: renderedPassage)
                .presentationDetents([.medium, .large])
                .presentationContentInteraction(.automatic)
        }
        // Open AnnotationEditorSheetView when a verse label indicator tap sets annotationEditor
        // (saving bumps libraryRepository.changeCount; ContentView refreshes the indicators)
        .sheet(item: $annotationEditor) { editor in
            AnnotationEditorSheetView(
                editor: editor,
                bibleCatalogStore: bibleCatalogStore)
                .presentationDragIndicator(.visible)
        }
        // trigger slight haptic on selection change
        .sensoryFeedback(.selection, trigger: readerStore.selectedVerses)
    }

    // MARK: Functions (Private)

    /// VoiceOver description of this paragraph's highlighted verses (empty when there are none)
    private func highlightedVersesAccessibilityValue(for paragraph: RenderedParagraph) -> String {
        var paragraphVerses = Set<Int>()

        for run in paragraph.runs {
            guard let verseRange = run.verseRange else { continue }
            let lastVerse = max(verseRange.endVerse ?? verseRange.startVerse, verseRange.startVerse)
            paragraphVerses.formUnion(verseRange.startVerse...lastVerse)
        }

        let highlightedVerses = paragraphVerses
            .filter { readerStore.passageHighlightColors[$0] != nil }
            .sorted()

        guard !highlightedVerses.isEmpty else { return "" }

        let verseList = highlightedVerses
            .map { String($0) }
            .formatted(.list(type: .and))

        return highlightedVerses.count == 1
            ? String(localized: "Highlighted verse \(verseList)",
                     comment: "VoiceOver value on a Reader paragraph with one highlighted verse")
            : String(localized: "Highlighted verses \(verseList)",
                     comment: "VoiceOver value on a Reader paragraph with several highlighted verses")
    }

    /// Handle updating verse tap selection in store + calculating delta + animating text
    private func handleVerseSelection(components: URLComponents,
                                      queryItems: [URLQueryItem],
                                      startVerse: Int) {
        // start verse / end verse ...
        // tapped verse's upper bound can be defined as "ev ?? sv"
        let endVerse = Int(queryItems.first(where: { $0.name == "ev" })?.value ?? "")

        // Snapshot what's already fully highlighted BEFORE we change anything.
        // Anything that may be mid-reveal becomes settled (fully animated) instantly so that
        //   it stays put and progress = 0 can't hide/flash it mid-animation
        //   (progress only affects revealing set)
        let previous = readerStore.selectedVerses
        settledVerses = previous

        // #1: update logical selection FIRST so we can read the result
        // Animated on its own so the tab bar accessory reacts
        withAnimation(.snappy(duration: 0.35)) {
            readerStore.handleVerseSelection(startVerse: startVerse,
                                             endVerse: endVerse)
        }

        // #2: now "new" is the post-change selection
        let new = readerStore.selectedVerses

        VerseSelectionTip().invalidate(reason: .actionPerformed)

        if let new {
            // Extend/fresh = the new range fully contains the old one (or there was none).
            let isExtend: Bool

            // require new to be strictly bigger than old
            if let previous {
                isExtend = new != previous
                    && new.lowerBound <= previous.lowerBound
                    && new.upperBound >= previous.upperBound
            } else {
                isExtend = true
            }

            if isExtend {
                // delta is only the newly grown side
                let delta: ClosedRange<Int>
                if let previous {
                    if new.lowerBound < previous.lowerBound {
                        delta = new.lowerBound...(previous.lowerBound - 1)
                    } else {
                        delta = (previous.upperBound + 1)...new.upperBound
                    }
                } else {
                    delta = new
                }

                // #3: tell the renderer WHAT to reveal, reset progress, THEN animate it
                // Renderer's draw() runs every frame while progress moves 0 to 1
                revealingVerses = delta
                revealProgress = 0
                withAnimation(.snappy(duration: 0.35)) {
                    revealProgress = 1
                }
            } else {
                // Shrink/isolate: no reveal, just settle smaller range
                fadeOutVerses(previous,
                              keeping: new)
            }
        } else {
            // Deselection: clear everything
            fadeOutVerses(previous)
        }
    }

    /// Reveal + scroll to a selection this view didn't make (e.g. opened from Library/Search)
    ///
    /// Taps already sync currentlyHighlightedVerses with the store, so they never reach here
    private func revealExternalSelection(scrollProxy: ScrollViewProxy) {
        guard let selectedVerses = readerStore.selectedVerses,
              selectedVerses != currentlyHighlightedVerses else {
            return
        }

        // no tap origin; renderer falls back to its default origin
        tappedParagraphIndex = nil
        tapLocation = nil

        settledVerses = nil
        revealingVerses = selectedVerses
        revealProgress = 0
        withAnimation(.snappy(duration: 0.35)) {
            revealProgress = 1
        }

        if let paragraphIndex = renderedPassage.paragraphIndex(containing: selectedVerses.lowerBound) {
            scrollProxy.scrollTo(paragraphIndex, anchor: .top)
        }
    }

    /// selection range IF it touches a paragraph's verses; otherwise nil (renderer draws
    ///   nothing for it in that paragraph either way)
    private static func overlap(_ verses: ClosedRange<Int>?,
                                with verseSpan: ClosedRange<Int>?) -> ClosedRange<Int>? {
        guard let verses, let verseSpan, verses.overlaps(verseSpan) else {
            return nil
        }
        return verses
    }

    /// what range is currently visible as highlighted?
    private var currentlyHighlightedVerses: ClosedRange<Int>? {
        let settledVerses = self.settledVerses
        let revealingVerses = self.revealingVerses

        if let settledVerses, let revealingVerses {
            let lowerBound = min(settledVerses.lowerBound, revealingVerses.lowerBound)
            let upperBound = max(settledVerses.upperBound, revealingVerses.upperBound)
            return lowerBound...upperBound
        } else {
            return settledVerses ?? revealingVerses
        }
    }

    /// handles deselection of all current/animating/animated verse selections
    private func fadeOutVerses(_ verses: ClosedRange<Int>?,
                               keeping remainingVerses: ClosedRange<Int>? = nil) {
        guard let verses else {
            return
        }

        fadingVerses = verses
        settledVerses = remainingVerses
        revealingVerses = nil

        fadeProgress = 1

        withAnimation(.snappy(duration: 0.35)) {
            fadeProgress = 0
        } completion: {
            fadingVerses = nil
        }
    }

    /// Fades the Listen Mode outline out of the previous verses and into the new ones
    private func crossFadeSpeakingVerses(to newRange: ClosedRange<Int>?) {
        guard newRange != speakingVerses else {
            return
        }

        let outgoing = speakingVerses
        fadingSpeakingVerses = outgoing
        speakingVerses = newRange
        speakingProgress = 0

        withAnimation(.easeInOut(duration: 0.15)) {
            speakingProgress = 1
        } completion: {
            // a newer cross-fade may have started; only clear the outline this one faded out
            if fadingSpeakingVerses == outgoing {
                fadingSpeakingVerses = nil
            }
        }
    }
}

/// Scripture text for 1 para drawn w/ verse highlights
///
/// Equatable so a verse tap only rebuilds and redraws paragraphs whose highlight values changed
///   instead of every paragraph in the chapter
private struct ReaderPassageParagraphText: View, Equatable {
    let paragraph: RenderedParagraph
    let readerTheme: ReaderThemeResolved
    let dynamicTypeSize: DynamicTypeSize
    let settledVerses: ClosedRange<Int>?
    let revealingVerses: ClosedRange<Int>?
    let fadingVerses: ClosedRange<Int>?
    let annotatedVerses: Set<Int>
    let activelySpeakingVerses: ClosedRange<Int>?
    let fadingSpeakingVerses: ClosedRange<Int>?
    let tapOrigin: CGPoint?
    let progress: CGFloat
    let fadeProgress: CGFloat
    let speakingProgress: CGFloat
    let persistedHighlights: [Int: VerseAnnotationHighlightColor]

    var body: some View {
        // Built once per body evaluation; the timeline below only redraws it each frame
        let text = PassageTextRenderer.text(for: paragraph.runs,
                                            readerTheme: readerTheme,
                                            dynamicTypeSize: dynamicTypeSize,
                                            footnoteMarkerMode: .collapsed)
            // custom leading padding for inline/block quote styles
            .padding(.leading, PassageTextRenderer.leadingPadding(for: paragraph.style))

        // only runs while this paragraph has a selection on screen
        VerseSelectionTimeline(isActive: settledVerses != nil
                               || revealingVerses != nil
                               || fadingVerses != nil) { selectionTime in
            // custom TextRenderer to support verse highlights w/ animations
            text.textRenderer(VerseHighlightRenderer(
                settledVerses: settledVerses,
                revealingVerses: revealingVerses,
                fadingVerses: fadingVerses,
                annotatedVerses: annotatedVerses,
                activelySpeakingVerses: activelySpeakingVerses,
                fadingSpeakingVerses: fadingSpeakingVerses,
                tapOrigin: tapOrigin,
                progress: progress,
                fadeProgress: fadeProgress,
                speakingProgress: speakingProgress,
                selectionTime: selectionTime,
                bookmarkColor: readerTheme.backgroundColor,
                persistedHighlights: persistedHighlights,
                darkHighlightOpacity: readerTheme.basePreset.darkHighlightOpacity))
        }
    }
}

/// Footnote tap areas + Listen scroll markers placed over 1 paragraph's laid-out text
///
/// Equatable so scrolling doesn't walk every paragraph's text layout again on each frame
private struct ReaderPassageParagraphOverlay: View, Equatable {

    // MARK: Properties

    let layouts: [Text.Layout]
    /// Where each layout's (0, 0) sits inside the overlay
    let origins: [CGPoint]
    /// Overlay size (= paragraph size)
    let size: CGSize

    /// Setting this opens ReaderPassageFootnoteSheetView
    @Binding var selectedVerseRangeForFootnote: RenderedVerseRange?

    // MARK: Views

    var body: some View {
        // stacked on top of each other from the top-left corner, like in the parent GeometryReader
        ZStack(alignment: .topLeading) {
            ForEach(footnoteTapTargets) { target in
                Color.clear
                    .contentShape(Rectangle())
                    .frame(width: target.rect.width, height: target.rect.height)
                    .position(x: target.rect.midX, y: target.rect.midY)
                    .onTapGesture {
                        selectedVerseRangeForFootnote = target.verseRange
                    }
                    // VoiceOver uses the marker's link instead
                    .accessibilityHidden(true)
            }
            // invisible 1 pt markers at each verse's first line,
            //   so Listen auto-scroll can target the verse itself
            // ForEach identity is the plain verse Int; scrollTo targets
            //   VerseMarkerID, so it lands on the 1 pt marker only, not
            //   the paragraph-sized ForEach item
            ForEach(verseMarkers, id: \.verse) { marker in
                // spacer pushes the marker down to the verse's line;
                //   .position would make the marker fill the paragraph
                VStack(spacing: 0) {
                    Color.clear
                        .frame(height: max(0, marker.minY))
                    Color.clear
                        .frame(height: 1)
                        .id(marker.scrollID)
                    Spacer(minLength: 0)
                }
                .frame(width: size.width, height: size.height, alignment: .top)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    // MARK: Functions

    /// The binding is left out: it always points at the same ReaderPassageView state
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.size == rhs.size
            && lhs.origins == rhs.origins
            && lhs.layouts == rhs.layouts
    }

    // MARK: Properties (Computed, Private)

    /// Tap areas for the collapsed footnote markers in a paragraph, in the overlay's coordinates
    ///
    /// Each area ends at the marker run's right edge (the "† " run ends where the next verse label
    /// starts), reaches up to 44 pt left but never over an earlier verse label on the same line,
    /// and spans the marker's line top to bottom. A footnote area never covers a verse label.
    private var footnoteTapTargets: [FootnoteTapTarget] {
        let preferredWidth: CGFloat = 44
        var targets: [FootnoteTapTarget] = []

        for (layout, origin) in zip(layouts, origins) {
            for line in layout {
                let lineRect = line.typographicBounds.rect
                // right edge of the last verse label seen on this line
                var labelMaxX = -CGFloat.infinity

                for run in line {
                    let runRect = run.typographicBounds.rect

                    if run[VerseLabelAttribute.self] != nil {
                        labelMaxX = runRect.maxX
                    } else if let marker = run[FootnoteMarkerAttribute.self],
                              !targets.contains(where: { $0.verseRange == marker.verseRange }) {
                        let minX = max(runRect.maxX - preferredWidth, labelMaxX)
                        let rect = CGRect(x: minX,
                                          y: lineRect.minY,
                                          width: runRect.maxX - minX,
                                          height: lineRect.height)
                        targets.append(FootnoteTapTarget(verseRange: marker.verseRange,
                                                         rect: rect.offsetBy(dx: origin.x, dy: origin.y)))
                    }
                }
            }
        }

        return targets
    }

    /// Scroll markers for the verses that start in a paragraph in the overlay's coordinates
    ///
    /// One marker per verse, at the top of the line holding the verse's first body run
    /// (VerseNumberAttribute), so a verse starting mid-line scrolls to that whole line.
    private var verseMarkers: [VerseMarker] {
        var markers: [VerseMarker] = []
        var seenVerses = Set<Int>()

        for (layout, origin) in zip(layouts, origins) {
            for line in layout {
                let lineMinY = line.typographicBounds.rect.minY

                for run in line {
                    guard let verse = run[VerseNumberAttribute.self]?.number,
                          seenVerses.insert(verse).inserted else {
                        continue
                    }
                    markers.append(VerseMarker(verse: verse, minY: lineMinY + origin.y))
                }
            }
        }

        return markers
    }
}

/// One enlarged footnote marker tap area; one marker per verse range, so the range is the ID
private struct FootnoteTapTarget: Identifiable {
    let verseRange: RenderedVerseRange
    let rect: CGRect

    var id: RenderedVerseRange { verseRange }
}

/// Used for listen auto-scroll IDs; wrapped so it can't collide with the Int paragraph IDs
private struct VerseMarkerID: Hashable {
    let verse: Int
}

/// One scroll target per verse, placed at the top of the verse's first line
private struct VerseMarker {
    let verse: Int
    /// top of the verse's first line, from the paragraph's top
    let minY: CGFloat
    /// scrollTo target; a different type from the ForEach identity (verse)
    var scrollID: VerseMarkerID {
        VerseMarkerID(verse: verse)
    }
}

// MARK: Xcode Canvas Previews

#Preview {
    let environment = PreviewEnvironment(libraryRepository: PreviewFixtures.seededLibraryRepository())

    // Drive the real load path so passageHighlightColors is populated exactly as
    // it is at runtime — no ReaderStore preview-only surface required.
    ReaderPassagePreviewHost(readerStore: environment.readerStore)
        .previewEnvironment(environment)
}

/// Preview-only host: drives ReaderStore through its public load lifecycle, then
/// renders ReaderPassageView from the store's own rendered passage.
private struct ReaderPassagePreviewHost: View {
    let readerStore: ReaderStore

    var body: some View {
        Group {
            if let renderedPassage = readerStore.selectedRenderedPassage {
                ReaderPassageView(renderedPassage: renderedPassage)
                    .id(readerStore.selectedReference)
            } else {
                ProgressView()
            }
        }
        .task {
            await readerStore.loadTranslationsAndBooks()
            await readerStore.loadSelectedPassage()
        }
    }
}
