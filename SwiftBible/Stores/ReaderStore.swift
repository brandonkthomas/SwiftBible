//
//  ReaderStore.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 6/27/26.
//

import Observation
import OSLog

/// Flow: BibleRepository & BibleCatalogStore -> ReaderStore -> ReaderView / picker UI
///
/// final: cannot be subclassed; buys us shared, mutable, observable state
///  (when compared to a struct)
/// \@Observable: one source of truth that many views read & mutations are seen
///  immediately by all observers.
///
/// Owns:
/// - selected translation (available translations owned by BibleCatalogStore)
/// - selected book for the selected translation (available books owned by BibleCatalogStore)
/// - selected chapter
/// - loading / error states
/// - selected verse range (tap-to-select and take action)
/// - TODO: last-read restoration
@Observable
final class ReaderStore {

    // MARK: Properties

    var loadState: ReaderLoadState = .idle
    var passageLoadState: PassageLoadState = .idle

    // MARK: Properties (Selections)

    var selectedTranslation: Translation?

    var selectedBook: Book?
    var selectedChapter: Chapter?

    /// Tracks tapped verse(s) for use with verse actions
    ///
    /// Updated by ReaderPassageView => ReaderStore.handleVerseSelection()
    var selectedVerses: ClosedRange<Int>?

    var selectedPassage: Passage?
    var selectedPassageKey: BiblePassageKey? {
        guard let selectedTranslation,
              let selectedBook,
              let selectedChapter else {
            return nil
        }
        return BiblePassageKey(translationID: selectedTranslation.id,
                               bookCode: selectedBook.code,
                               chapter: selectedChapter.number)
    }
    var selectedRenderedPassage: RenderedPassage?

    // MARK: Properties (Computed, Collections)
    // owned by BibleCatalogStore

    var translations: [Translation] {
        bibleCatalogStore.translations
    }
    
    var books: [Book] {
        guard let selectedTranslation else {
            return []
        }
        return bibleCatalogStore.books(for: selectedTranslation.id) ?? []
    }

    // MARK: Properties (Computed)

    var selectedReference: ScriptureReference? {
        get {
            guard let selectedTranslation,
                  let selectedBook,
                  let selectedChapter else {
                return nil
            }
            return ScriptureReference(translationID: selectedTranslation.id,
                                      bookCode: selectedBook.code,
                                      chapter: selectedChapter.number,
                                      startVerse: nil,
                                      endVerse: nil)
        }
    }

    /// i.e. "Genesis 1"
    var selectedReferenceFriendlyName: String? {
        guard let selectedBook,
              let selectedChapter else {
            return nil
        }
        return "\(selectedBook.displayName) \(selectedChapter.number)"
    }

    /// Does the current selection contain a highlight annotation?
    var selectionContainsHighlight: Bool {
        // do we have a selection?
        guard let selectedVerses else {
            return false
        }
        return selectedVerses.contains { passageHighlightColors[$0] != nil }
    }

    /// Highlight colors present in the current selection (in verse order)
    var selectionHighlightColors: [VerseAnnotationHighlightColor]? {
        // do we have a selection?
        guard let selectedVerses else {
            return nil
        }
        return selectedVerses.compactMap { passageHighlightColors[$0] }
    }

    /// Plain scripture text for the current selection (no verse labels or footnote markers)
    ///
    /// Paragraphs are joined with a single space
    var selectedVersesText: String? {
        guard let selectedVerses,
              let selectedRenderedPassage else {
            return nil
        }
        let selectedRange = RenderedVerseRange(range: selectedVerses)

        let paragraphTexts = selectedRenderedPassage.paragraphs.compactMap { paragraph -> String? in
            var text = ""
            for run in paragraph.runs where run.verseRange?.overlaps(verseRange: selectedRange) == true {
                switch run {
                case .text(let runText, _), .styledText(let runText, _, _):
                    // Parsed runs are trimmed; match the renderer's spacing between runs
                    text += runText + PassageTextRenderer.trailingSeparator(after: runText)
                case .verseLabel:
                    // Label supplies a space when the prior run didn't (i.e. ends in “)
                    if let last = text.last, !last.isWhitespace {
                        text += " "
                    }
                case .footnoteMarker:
                    break
                }
            }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }

        return paragraphTexts.isEmpty ? nil : paragraphTexts.joined(separator: " ")
    }

    /// Can we navigate backward by 1 chapter right now given the current selection + loaded collections?
    var previousAdjacentChapterExists: Bool {
        guard let selectedChapterNumber = self.selectedChapter?.number else {
            return false
        }
        return selectedChapterNumber > 1
        || self.selectedBook != self.books.first
    }

    /// Can we navigate forward by 1 chapter right now given the current selection + loaded collections?
    var nextAdjacentChapterExists: Bool {
        guard let selectedBook = self.selectedBook,
              let selectedChapterNumber = self.selectedChapter?.number else {
            return false
        }
        return selectedChapterNumber < selectedBook.chapters.count
        || self.selectedBook != self.books.last
    }

    /// disable if we are loading OR at start of Bible
    /// - Dont check passageLoadState right now as we want to be able to quickly tap the button while loading
    var isPrevNavigationDisabled: Bool {
        self.loadState != .loaded //  || readerStore.passageLoadState != .loaded
        || !self.previousAdjacentChapterExists
    }

    /// disable if we are loading OR at end of Bible
    /// - Dont check passageLoadState right now as we want to be able to quickly tap the button while loading
    var isNextNavigationDisabled: Bool {
        self.loadState != .loaded //  || readerStore.passageLoadState != .loaded
        || !self.nextAdjacentChapterExists
    }

    // MARK: Properties (Private)

    /// Authority for all cached/loaded Passages
    ///
    /// Also contains BibleRepository API (Bible passage) command implementations
    private let passageStore: BiblePassageStore

    /// Authority for all available Translations
    private let bibleCatalogStore: BibleCatalogStore

    /// Storage for settings / small saved states
    private let preferencesStore: PreferencesStore

    /// User storage command implementations
    private let libraryRepository: any LibraryRepository

    /// User highlight colors for the currently-selected passage
    private(set) var passageHighlightColors: [Int: VerseAnnotationHighlightColor] = [:]

    /// All verse numbers in the currently selected reference which have either a note or tag annotations
    /// Set by loadPassageHighlights()
    private(set) var passageVersesWithTextAnnotations: Set<Int> = []

    /// Attempt to load this translation first if nothing else was saved/requested
    static let defaultTranslationAbbreviation: String = "NIV"

    /// OS Logging
    private static let logger = Logger(subsystem: "SwiftBible", category: "ReaderStore")

    // MARK: Init

    init(passageStore: BiblePassageStore,
         catalogStore: BibleCatalogStore,
         preferencesStore: PreferencesStore,
         libraryRepository: LibraryRepository) {
        self.passageStore = passageStore
        self.bibleCatalogStore = catalogStore
        self.preferencesStore = preferencesStore
        self.libraryRepository = libraryRepository
    }

    // MARK: Functions

    /// Ask catalogStore to load a collection of available Translations w/ optional languageTag filter
    func loadTranslationsAndBooks(languageTag: String? = "en") async {
        Self.logger.debug("ENTRY ReaderStore.loadTranslationsAndBooks(languageTag: \(languageTag ?? "nil", privacy: .public))")

        // Only load if we're not doing anything right now OR if we failed previously
        // (allow retries)
        switch loadState {
        case .idle, .failed(_), .offline:
            break
        default:
            return
        }

        self.loadState = .loading

        do {
            try await bibleCatalogStore.loadTranslations(languageTag: languageTag)

            // ensure there's at least one translation
            guard let firstTranslation = self.translations.first else {
                clearAllStates()
                self.loadState = .emptyTranslations
                return
            }

            // Attempt to read last-saved translation
            // If none, default to NIV
            // If no NIV, fall back to first
            if let readerPosition = preferencesStore.readerPosition,
               let savedTranslation = self.translations.first(where: { $0.id == readerPosition.translationID }) {
                self.selectedTranslation = savedTranslation
                await loadBooks(preferredBookCode: readerPosition.bookCode,
                                preferredChapterNumber: readerPosition.chapter)
                return
            } else if let niv = self.translations.first(where: { $0.abbreviation == ReaderStore.defaultTranslationAbbreviation }) {
                self.selectedTranslation = niv
            } else {
                self.selectedTranslation = firstTranslation
            }

            await loadBooks()
        } catch {
            // TODO: log exception
            clearAllStates()
            self.loadState = error.isOfflineError
                ? .offline
                : .failed(String(localized: "An error occurred while loading Bibles."))
        }
    }

    /// If translation ID exists in catalogStore, select it and reload self.books + self.chapters
    func selectTranslationAndReloadAll(id: Translation.ID) async {
        Self.logger.debug("ENTRY ReaderStore.selectTranslationAndReloadAll(id: \(id, privacy: .public))")

        guard let requestedTranslation = bibleCatalogStore.translation(for: id) else {
            return
        }

        // Store now for attempted restoration after we refresh
        let previousBookId = self.selectedBook?.id
        let previousChapterId = self.selectedChapter?.id

        // Select Translation + refresh available Books/Chapters
        self.selectedTranslation = requestedTranslation
        await self.loadBooks()

        // sanity check
        guard self.loadState == .loaded else {
            return
        }

        // Attempt to restore previous Book/Chapter selection w/o reloading
        if let previousBookId, let previousChapterId {
            await self.selectBookAndChapter(bookID: previousBookId,
                                            chapterID: previousChapterId,
                                            reloadPassage: false)
        }

        // Regardless of prev selection state, clear + load current passage
        clearPassageStates()
        await loadSelectedPassage()
    }

    /// Selects a translation ID, book ID + chapter ID in one pass, then loads the passage
    ///
    /// Books are only reloaded if the translation changes. If the book/chapter doesn't
    /// exist in the requested translation, the translation's default selection is kept.
    func selectTranslationBookAndChapter(translationID: Translation.ID,
                                         bookID: Book.ID,
                                         chapterID: Chapter.ID,
                                         selectingVerses verses: ClosedRange<Int>? = nil) async {
        Self.logger.debug("ENTRY ReaderStore.selectTranslationBookAndChapter(translationID: \(translationID, privacy: .public), bookID: \(bookID, privacy: .public), chapterID: \(chapterID, privacy: .public))")

        guard let requestedTranslation = bibleCatalogStore.translation(for: translationID) else {
            return
        }

        // Select Translation + refresh available Books/Chapters only when it changes
        if self.selectedTranslation?.id != requestedTranslation.id {
            self.selectedTranslation = requestedTranslation
            await self.loadBooks()
        }

        // sanity check
        guard self.loadState == .loaded else {
            return
        }

        // Select Book/Chapter w/o reloading (falls back to current selection if missing)
        await self.selectBookAndChapter(bookID: bookID,
                                        chapterID: chapterID,
                                        reloadPassage: false)

        // Regardless of selection result, clear + load current passage
        clearPassageStates()
        await loadSelectedPassage()

        // finally, set selected verses IF provided and all these criteria are met
        if passageLoadState == .loaded,
           selectedBook?.id == bookID,
           selectedChapter?.id == chapterID,
           let verses,
           let selectedRenderedPassage,
           let lastVerseNumber = selectedRenderedPassage.lastVerseNumber,
           lastVerseNumber > 0 {
            // clamp to the chapter's verses; select nothing if the request falls entirely outside it
            let chapterVerses = 1...lastVerseNumber
            if chapterVerses.overlaps(verses) {
                self.selectedVerses = verses.clamped(to: chapterVerses)
            }
        }
    }

    /// Selects a book ID + chapter ID if they exist
    func selectBookAndChapter(bookID: Book.ID,
                              chapterID: Chapter.ID,
                              reloadPassage: Bool) async {
        Self.logger.debug("ENTRY ReaderStore.selectBookAndChapter(bookID: \(bookID, privacy: .public), chapterID: \(chapterID, privacy: .public))")

        guard let requestedBook = self.books.first(where: { $0.id == bookID }),
              let requestedChapter = requestedBook.chapters.first(where: { $0.id == chapterID }) else {
            clearPassageStates() // invalidate passage selection
            return
        }

        self.selectedBook = requestedBook
        self.selectedChapter = requestedChapter

        // invalidate passage selection then optionally refresh
        clearPassageStates()

        if reloadPassage {
            await self.loadSelectedPassage()
        }
    }

    /// Load the selected passage from calculated selectedReference property
    func loadSelectedPassage() async {
        Self.logger.debug("ENTRY ReaderStore.loadSelectedPassage()")

        guard let selectedReference else {
            self.passageLoadState = .failed(String(localized: "No passage selected."))
            return
        }

        // Only load if we're not doing anything right now OR if we failed previously
        // (allow retries)
        switch self.passageLoadState {
        case .idle, .failed(_), .offline:
            break
        default:
            return
        }

        self.passageLoadState = .loading

        do {
            // Try to retrieve passage HTML + parse into SwiftBible.Passage + mark result as selected
            // We need to request cache results first via passageStore
            let key = BiblePassageKey(translationID: selectedReference.translationID,
                                      bookCode: selectedReference.bookCode,
                                      chapter: selectedReference.chapter)

            let loadedPassage = try await passageStore.passage(for: key)

            self.selectedPassage = loadedPassage.passage

            var renderedPassage = loadedPassage.renderedPassage
            renderedPassage.referenceBookAndChapterDisplayName = selectedReferenceFriendlyName

            self.selectedRenderedPassage = renderedPassage

            // we're done at this point; anything below here is supplementary
            // + will NOT prevent loading
            loadPassageHighlights(for: selectedReference)

            // we're done
            self.passageLoadState = .loaded

            // lastly, save this current passage so we can restore from it on next app restart
            preferencesStore.readerPosition = .init(translationID: selectedReference.translationID,
                                                    bookCode: selectedReference.bookCode,
                                                    chapter: selectedReference.chapter)
        } catch {
            // TODO: log exception
            self.selectedPassage = nil
            self.selectedRenderedPassage = nil
            self.passageLoadState = error.isOfflineError
                ? .offline
                : .failed(String(localized: "An error occurred while loading the selected passage."))
        }
    }

    /// Called by ContentView whenever NetworkMonitor reports a new reading
    ///
    /// - Connected: retry anything that failed (translations/books then passage)
    /// - Disconnected: when passages are online-only, take shown passage off screen
    func networkConnectionChanged(isConnected: Bool) async {
        guard isConnected else {
            guard ArtificialNetworkConstraint.isNetworkRequired,
                  passageLoadState == .loaded else {
                return
            }

            clearPassageStates()
            self.passageLoadState = .offline
            return
        }

        var didReloadCatalog = false

        switch loadState {
        case .failed(_), .offline:
            await loadTranslationsAndBooks()
            didReloadCatalog = true
        default:
            break
        }

        guard loadState == .loaded else {
            return
        }

        switch passageLoadState {
        case .failed(_), .offline:
            await loadSelectedPassage()
        case .idle where didReloadCatalog:
            // a fresh catalog load leaves the passage idle; ReaderView's .task already ran
            await loadSelectedPassage()
        default:
            break
        }
    }

    /// Called by ReaderPassageView to refresh current verse selection state
    /// according to tapped verse's metadata
    func handleVerseSelection(startVerse: Int,
                              endVerse: Int?) {
        let top = endVerse ?? startVerse

        // nothing currently selected...
        // select current tap target only
        guard let current = self.selectedVerses else {
            self.selectedVerses = startVerse...top
            return
        }

        switch startVerse {
        // sv falls inside current selection range...
        case current: // Swift compares Int to ClosedRange<Int> here using ~=
            // tapped verse IS the entire selection: deselect
            // tapped verse is the first verse: trim it off the start
            // tapped verse is the last verse: trim it off the end
            // otherwise (tapped verse is in the middle): select just the tapped range
            if current == startVerse...top {
                self.selectedVerses = nil
            } else if startVerse == current.lowerBound && top < current.upperBound {
                self.selectedVerses = (top + 1)...current.upperBound
            } else if top == current.upperBound {
                self.selectedVerses = current.lowerBound...(startVerse - 1)
            } else {
                self.selectedVerses = startVerse...top
            }
        // sv is below current selection range...
        // add the difference to the selection
        case ..<current.lowerBound: // ..<x is Swift one-sided range
            self.selectedVerses = startVerse...current.upperBound
        // sv is above current selection range...
        // add the difference to the selection
        default:
            self.selectedVerses = current.lowerBound...top
        }
    }

    /// Save the selected verse range as some annotation content w/ provided data
    func save(_ content: AnnotationContent) {
        Self.logger.debug("ENTRY ReaderStore.save()")

        // Ensure current selection
        guard let selectedVerses,
              let selectedReference else {
            return
        }

        // Try to build annotation
        let annotation = VerseAnnotation(reference: selectedReference,
                                         selectedVerses: selectedVerses,
                                         content: content)

        guard let annotation else {
            return
        }

        // Try to save
        do {
            try libraryRepository.save(annotation)
        } catch {
            Self.logger.error("Unable to save annotation: \(error.localizedDescription)")
            return
        }

        // Refresh highlights
        loadPassageHighlights(for: selectedReference)

        // Deselect
        self.selectedVerses = nil
    }

    /// Delete all highlights in selected verse range
    func deleteHighlights() {
        Self.logger.debug("ENTRY ReaderStore.deleteHighlight()")

        // Ensure current selection
        guard let selectedVerses,
              let selectedReference else {
            return
        }

        // Try to find + delete
        do {
            let annotations = try libraryRepository.annotations(for: selectedReference)
            let highlightedAnnotations = annotations.filter {
                if case .highlight = $0.content {
                    return true
                }

                return false
            }

            // loop over all highlights: parse range + detect overlap + delete
            for annotation in highlightedAnnotations {
                let annotationRange = annotation.startVerse...(annotation.endVerse ?? annotation.startVerse)
                // does this annotation contain ANY of our selected verses?
                guard annotationRange.overlaps(selectedVerses) else { continue }

                // try to delete
                do {
                    try libraryRepository.delete(annotation.id)
                } catch {
                    Self.logger.error("Unable to delete annotation \(annotation.id): \(error.localizedDescription)")
                    continue
                }
            }
        } catch {
            Self.logger.error("Unable to delete annotations: \(error.localizedDescription)")
            return
        }

        // Refresh highlights
        loadPassageHighlights(for: selectedReference)

        // Deselect
        self.selectedVerses = nil
    }

    /// Select the next/prev chapter
    func selectAdjacentChapter(_ direction: ChapterNavigationDirection) async {
        guard let selectedBook,
              let selectedChapter,
              let bookIndex = books.firstIndex(where: {
                  $0.id == selectedBook.id
              }),
              let chapterIndex = selectedBook.chapters.firstIndex(where: {
                  $0.id == selectedChapter.id
              }) else {
            return
        }

        let destination: (book: Book, chapter: Chapter)?

        switch direction {
        case .previous:
            destination = previousChapter(
                bookIndex: bookIndex,
                chapterIndex: chapterIndex
            )
        case .next:
            destination = nextChapter(
                bookIndex: bookIndex,
                chapterIndex: chapterIndex
            )
        }

        guard let destination else {
            return
        }

        await selectBookAndChapter(
            bookID: destination.book.id,
            chapterID: destination.chapter.id,
            reloadPassage: true
        )
    }

    /// Build AnnotationEditor session from the current ReaderStore's selections
    func makeAnnotationEditor() -> AnnotationEditor? {
        guard let reference = self.selectedReference,
              let verses = self.selectedVerses else {
            return nil
        }

        return AnnotationEditor(
            reference: reference,
            selectedVerses: verses,
            libraryRepository: self.libraryRepository
        )
    }

    /// Build AnnotationEditor session for the note/tag annotation covering a tapped verse label
    ///
    /// Uses the annotation's full verse range rather than the current selection
    func makeAnnotationEditor(forAnnotatedVerse verse: Int) -> AnnotationEditor? {
        guard let reference = self.selectedReference else {
            return nil
        }

        do {
            let annotations = try libraryRepository.annotations(for: reference)

            guard let annotation = VerseAnnotationHelpers.getTextAnnotation(
                for: annotations,
                reference: reference,
                verse: verse
            ) else {
                return nil
            }

            return AnnotationEditor(annotation: annotation,
                                    libraryRepository: self.libraryRepository)
        } catch {
            Self.logger.error("Unable to load annotations: \(error.localizedDescription)")
            return nil
        }
    }

    /// Refresh current highlights cache for current selectedReference
    ///
    /// Called once, from ContentView's .onChange(of: libraryRepository.changeCount), so
    /// writers outside ReaderStore never call this themselves
    func refreshPassageHighlights() {
        guard let selectedReference else {
            return
        }
        loadPassageHighlights(for: selectedReference)
    }

    // MARK: Functions (Load; Private)

    /// Load a collection of available Books via BibleCatalogStore;
    /// select first chapter
    private func loadBooks(preferredBookCode: String? = nil,
                           preferredChapterNumber: Int? = nil) async {
        Self.logger.debug("ENTRY ReaderStore.loadBooks()")

        guard let selectedTranslation else {
            return
        }

        do {
            // load via BibleCatalogStore
            try await bibleCatalogStore.loadBooks(for: selectedTranslation.id)

            // ensure there's at least one book
            guard let firstBook = self.books.first else {
                clearBookChapterAndPassageStates()
                self.loadState = .emptyBooks
                return
            }

            // If we passed in a preferred book selection, use that
            // Else, use first book
            if let preferredBookCode,
               let preferredBook = books.first(where: { $0.code == preferredBookCode }) {
                self.selectedBook = preferredBook
            } else {
                self.selectedBook = firstBook
            }

            // ensure there's at least one chapter
            guard let firstChapter = self.selectedBook!.chapters.first else {
                clearBookChapterAndPassageStates()
                self.loadState = .emptyChapters
                return
            }

            // If we passed in a preferred chapter selection, use that
            // Else, use first chapter
            if let preferredChapterNumber,
               let preferredChapter = self.selectedBook!.chapters.first(where: { $0.number == preferredChapterNumber }) {
                self.selectedChapter = preferredChapter
            } else {
                self.selectedChapter = firstChapter
            }

            self.loadState = .loaded // done
        } catch {
            // TODO: log exception
            clearBookChapterAndPassageStates()
            self.loadState = error.isOfflineError
                ? .offline
                : .failed(String(localized: "Unable to load books and chapters."))
        }
    }

    /// retrieve + assign a passage's user stored highlights
    private func loadPassageHighlights(for reference: ScriptureReference) {
        Self.logger.debug("ENTRY ReaderStore.loadPassageHighlights(for: \(reference.passageID, privacy: .public))")

        do {
            let annotations = try libraryRepository.annotations(for: reference)

            passageHighlightColors = VerseAnnotationHelpers.getPassageHighlightColors(
                for: annotations,
                reference: reference
            )

            passageVersesWithTextAnnotations = VerseAnnotationHelpers.getPassageVersesWithTextAnnotations(
                for: annotations,
                reference: reference
            )
        } catch {
            passageHighlightColors = [:]
            passageVersesWithTextAnnotations = []
            // this is supplementary; no need to fail
        }
    }

    /// Try to select the prev chapter in order w/ wrap around for prev book
    private func previousChapter(
        bookIndex: Int,
        chapterIndex: Int
    ) -> (book: Book, chapter: Chapter)? {
        let currentBook = books[bookIndex]

        // Previous chapter in current book
        if chapterIndex > currentBook.chapters.startIndex {
            let previousChapterIndex =
                currentBook.chapters.index(before: chapterIndex)

            return (
                currentBook,
                currentBook.chapters[previousChapterIndex]
            )
        }

        // Already at first chapter of first book
        guard bookIndex > books.startIndex else {
            return nil
        }

        // Last chapter of previous book
        let previousBookIndex = books.index(before: bookIndex)
        let previousBook = books[previousBookIndex]

        guard let lastChapter = previousBook.chapters.last else {
            return nil
        }

        return (previousBook, lastChapter)
    }

    /// Try to select the next chapter in order w/ wrap around for next book
    private func nextChapter(
        bookIndex: Int,
        chapterIndex: Int
    ) -> (book: Book, chapter: Chapter)? {
        let currentBook = books[bookIndex]

        // Next chapter in current book
        if chapterIndex < currentBook.chapters.index(before: currentBook.chapters.endIndex) {
            let nextChapterIndex =
                currentBook.chapters.index(after: chapterIndex)

            return (
                currentBook,
                currentBook.chapters[nextChapterIndex]
            )
        }

        // Already at last chapter of last book
        guard bookIndex < books.index(before: books.endIndex) else {
            return nil
        }

        // First chapter of next book
        let nextBookIndex = books.index(after: bookIndex)
        let nextBook = books[nextBookIndex]

        guard let firstChapter = nextBook.chapters.first else {
            return nil
        }

        return (nextBook, firstChapter)
    }

    // MARK: Functions (State; Private)

    /// Clear selections, load/error states, highlight colors
    /// (loadState not modified)
    private func clearAllStates() {
        Self.logger.debug("ENTRY ReaderStore.clearAllStates()")
        clearTranslationStates()
        clearBookChapterAndPassageStates()
    }

    /// Clear selectedTranslation
    private func clearTranslationStates() {
        Self.logger.debug("ENTRY ReaderStore.clearTranslationStates()")
        self.selectedTranslation = nil
    }

    /// Clear selectedBook, selectedChapter, selectedVerses, selectedPassage, selectedRenderedPassage,
    /// passageLoadState, passageHighlightColors, passageVersesWithTextAnnotations
    private func clearBookChapterAndPassageStates() {
        Self.logger.debug("ENTRY ReaderStore.clearBookChapterPassageStates()")
        // book / chapter
        self.selectedBook = nil
        self.selectedChapter = nil
        // passage
        clearPassageStates()
    }

    /// Clear selected verses, passage, rendered passage, load state,
    /// private-tracked highlight colors, & private-tracked verse>annotation numbers
    private func clearPassageStates() {
        Self.logger.debug("ENTRY ReaderStore.clearPassageStates()")
        self.selectedVerses = nil // also clear verse selection
        self.selectedPassage = nil
        self.selectedRenderedPassage = nil
        self.passageLoadState = .idle
        self.passageHighlightColors = [:]
        self.passageVersesWithTextAnnotations = []
    }
}

enum ReaderLoadState: Equatable {
    case idle
    case loading
    case loaded
    case emptyTranslations
    case emptyBooks
    case emptyChapters
    /// No connection; auto reloads when we get network back
    case offline
    case failed(String)
}
