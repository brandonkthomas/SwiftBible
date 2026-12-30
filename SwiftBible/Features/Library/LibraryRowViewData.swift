//
//  LibraryRowViewData.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-09-24.
//

import Foundation

/// All information required by LibraryRowView (consolidated for ease of construction by cache/etc)
struct LibraryRowViewData: Equatable {
    /// Annotation which this row represents
    let annotation: VerseAnnotation

    /// Runs for this passage (used for rendering actual verse using PassageTextRenderer)
    let renderedPassageRuns: [RenderedPassageRun]?

    /// Label for the passage (i.e. "Genesis 1:1-2")
    let passageLabel: String

    /// Label for the translation (i.e. "NIV")
    let translationLabel: String

    /// Optional reason for load failure
    let passageLoadFailure: LibraryPassageLoadFailure?

    /// Color of the highlight on the same verses (the annotation's own color if it's a highlight)
    let rangeHighlightColor: VerseAnnotationHighlightColor?

    /// Content types already on the same verses (including this annotation's own)
    let rangeContentTypes: Set<AnnotationContentType>

    init(annotation: VerseAnnotation,
         bibleCatalogStore: BibleCatalogStore,
         libraryStore: LibraryStore) {
        // Required calculations for self.renderedPassageRuns
        let passageForAnnotation = libraryStore.passage(for: annotation)
        let verseRange = RenderedVerseRange(range: annotation.verseRange)
        let renderedPassageRunsForAnnotation = passageForAnnotation?.renderedPassage.runs(for: verseRange)

        // Done -- assign and leave
        self.annotation = annotation
        self.renderedPassageRuns = renderedPassageRunsForAnnotation
        self.passageLabel = bibleCatalogStore.friendlyPassageName(for: annotation)
        self.translationLabel = bibleCatalogStore.translation(for: annotation.translationID)?.abbreviation ?? ""
        self.passageLoadFailure = libraryStore.passageLoadFailure(for: annotation)
        self.rangeHighlightColor = libraryStore.rangeHighlight(for: annotation)?.highlightColor
        self.rangeContentTypes = libraryStore.rangeContentTypes(for: annotation)
    }
}
