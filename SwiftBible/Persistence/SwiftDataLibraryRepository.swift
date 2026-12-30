//
//  SwiftDataLibraryRepository.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-07-12.
//

import CoreData
import Foundation
import OSLog
import SwiftData

@Observable
final class SwiftDataLibraryRepository: LibraryRepository {

    // MARK: Properties

    let container: ModelContainer
    let context: ModelContext

    // MARK: Properties (Private)

    /// See LibraryRepository.changeCount
    private(set) var changeCount: Int = 0

    /// Used for CoreData change observer
    @ObservationIgnored
    private var observerToken: (any NSObjectProtocol)?

    /// How long will we collect store changes before handling them all at once?
    private let storeChangeDelay: Duration

    /// Waits out storeChangeDelay; nil when no store change is waiting to be handled
    @ObservationIgnored
    private var storeChangeTask: Task<Void, Never>?

    /// Logger
    private static let logger = Logger(subsystem: "SwiftBible", category: "SwiftDataLibraryRepository")

    // MARK: Init

    /// Store ModelContainer and register CoreData remote change observer
    init(modelContainer: ModelContainer,
         storeChangeDelay: Duration = .seconds(1)) {
        self.container = modelContainer
        self.context = modelContainer.mainContext
        self.storeChangeDelay = storeChangeDelay

        // register observer
        let storeURL = modelContainer.configurations.first?.url
        let center = NotificationCenter.default

        observerToken = center.addObserver(
            forName: NSNotification.Name.NSPersistentStoreRemoteChange,
            object: nil,
            queue: OperationQueue.main
        ) { [weak self] note in // NotifCenter keeps closure until removeObserver(); make weak so deinit works
            guard note.userInfo?["storeURL"] as? URL == storeURL else { return }
            MainActor.assumeIsolated {
                self?.scheduleStoreChange()
            }
        }
    }

    /// Cleanup
    isolated deinit {
        if let observerToken {
            NotificationCenter.default.removeObserver(observerToken)
        }
        storeChangeTask?.cancel()
    }

    // MARK: Functions (Implementations)
    
    /// Map VerseAnnotation => StoredVerseAnnotation, insert into self.context, & save self.context
    func save(_ annotation: VerseAnnotation) throws {
        try stage(annotation)

        // Now we can try to persist the changes
        try context.save()
        changeCount += 1
    }

    #if DEBUG
    /// Saves test data in one go; one store change notification instead of one per annotation
    func seed(_ annotations: [VerseAnnotation]) throws {
        for annotation in annotations {
            try stage(annotation)
        }
        try context.save()
        changeCount += 1
    }
    #endif

    /// Inserts or updates an annotation in self.context without saving it
    private func stage(_ annotation: VerseAnnotation) throws {
        let storageContent = storageContent(for: annotation.content)
        let resolvedTags = try resolveTags(storageContent.tags)
        
        // Insert/update branch
        if let existingAnnotation = try fetch(by: annotation.id) {
            // We found an existing VerseAnnotation w/ this ID; update its mutable fields
            // directly (SwiftData tracks mutations for @Model)
            existingAnnotation.highlightColor = storageContent.highlightColor
            existingAnnotation.tags = resolvedTags
            existingAnnotation.note = storageContent.note
            existingAnnotation.updatedAt = .now
        } else {
            // There's no existing VerseAnnotation w/ this ID; insert a new one
            let storedVerseAnnotation = StoredVerseAnnotation(id: annotation.id,
                                                              translationID: annotation.translationID,
                                                              bookCode: annotation.bookCode,
                                                              chapter: annotation.chapter,
                                                              startVerse: annotation.startVerse,
                                                              endVerse: annotation.endVerse,
                                                              highlightColor: storageContent.highlightColor,
                                                              note: storageContent.note,
                                                              createdAt: annotation.createdAt,
                                                              updatedAt: annotation.updatedAt)
            storedVerseAnnotation.tags = resolvedTags
            
            // Stage the insertion
            context.insert(storedVerseAnnotation)
        }
    }
    
    /// Return all annotations for a specfiic reference
    func annotations(for reference: ScriptureReference) throws -> [VerseAnnotation] {
        let translationID = reference.translationID
        let bookCode = reference.bookCode
        let chapter = reference.chapter
        
        // Build a type-safe query expression -- this is translated into a store query (SQLite);
        //  Swift does NOT run this over in-memory objects
        let predicate = #Predicate<StoredVerseAnnotation> { annotation in
            annotation.translationID == translationID
            && annotation.bookCode == bookCode
            && annotation.chapter == chapter
        }
        
        // Now use the Predicate as the FetchDescriptor definition & try to search
        let fetchDescriptor = FetchDescriptor(predicate: predicate)
        let annotations: [StoredVerseAnnotation] = try context.fetch(fetchDescriptor)
        
        // Map + return results
        let verseAnnotations = map(from: annotations)
        return verseAnnotations
    }

    /// Return all stored annotations
    func allAnnotations() throws -> [VerseAnnotation] {
        // No predicate means we get all results
        let fetchDescriptor = FetchDescriptor<StoredVerseAnnotation>(predicate: nil)
        let annotations: [StoredVerseAnnotation] = try context.fetch(fetchDescriptor)

        // Map + return results
        let verseAnnotations = map(from: annotations)
        return verseAnnotations
    }

    /// Delete a StoredVerseAnnotation by ID (if found)
    func delete(_ id: UUID) throws {
        let annotation = try fetch(by: id)
        
        if let annotation {
            context.delete(annotation)
        }

        try context.save()
        changeCount += 1
    }

    /// Delete all StoredVerseAnnotations (DANGEROUS!)
    func deleteAll() throws {
        // Delete per-object (not batch) so relationships + CloudKit sync see each deletion
        for annotation in try fetchAll() {
            context.delete(annotation)
        }

        try context.save()
        changeCount += 1
    }

    /// Consolidate duplicate tags + repoint their annotations
    func mergeDuplicateTags() throws {
        let allTags = try context.fetch(FetchDescriptor<StoredTag>())
        let groupedTags = Dictionary(grouping: allTags,
                                     by: \.normalizedName)
        var didMerge = false

        for (_, tags) in groupedTags where tags.count > 1 {
            // Deterministic survivor so every device converges on the same tag
            let sortedTags = tags.sorted { $0.id.uuidString < $1.id.uuidString }
            guard let keeper = sortedTags.first else { continue }

            for duplicateTag in sortedTags.dropFirst() {
                // Repoint annotations before delete; .nullify would otherwise drop the tag
                for annotation in duplicateTag.annotations ?? [] {
                    var annotationTags = annotation.tags ?? []
                    annotationTags.removeAll { $0.id == duplicateTag.id }
                    if !annotationTags.contains(where: { $0.id == keeper.id }) {
                        annotationTags.append(keeper)
                    }
                    annotation.tags = annotationTags
                }
                context.delete(duplicateTag)
                didMerge = true
            }
        }

        guard didMerge else { return }
        try context.save()
        changeCount += 1
    }

    /// Handle a store change after storeChangeDelay, together with any others that arrive by then
    ///
    /// - iCloud posts many changes in a row while syncing-- each one handled reloads entire
    /// library view on mail thread
    /// - Later changes do not restart the delay
    private func scheduleStoreChange() {
        guard storeChangeTask == nil else { return }

        storeChangeTask = Task { [weak self, storeChangeDelay] in
            try? await Task.sleep(for: storeChangeDelay)
            guard !Task.isCancelled, let self else { return }

            // cleared first: a change arriving from here on needs its own run
            storeChangeTask = nil
            do {
                try handleStoreChange()
            } catch {
                Self.logger.error("scheduleStoreChange() > handleStoreChange() failed: \(error.localizedDescription)")
            }
        }
    }

    /// Call mergeDuplicateTags() and bump changeCount by 1 if it was not modified
    func handleStoreChange() throws {
        let preRunChangeCount = changeCount
        try mergeDuplicateTags()
        let postRunChangeCount = changeCount
        if preRunChangeCount == postRunChangeCount {
            changeCount += 1
        }
    }

    // MARK: Functions (Private)
    
    private func storageContent(for content: AnnotationContent)
    -> (
        highlightColor: VerseAnnotationHighlightColor?,
        note: String?,
        tags: [String]?
    ) {
        switch content {
        case .highlight(let color):
            return (color, nil, nil)
        case .note(let note):
            return (nil, note, nil)
        case .tags(let tags):
            return (nil, nil, tags)
        }
    }

    /// Precedence: highlight -> note -> tags (only one of these will ever exist per annotation unless something went wrong)
    private func annotationContent(from storedAnnotation: StoredVerseAnnotation) -> AnnotationContent? {
        if let highlightColor = storedAnnotation.highlightColor {
            return .highlight(highlightColor)
        }

        if let note = storedAnnotation.note,
           !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .note(note)
        }

        let tagNames = storedAnnotation.tags?
            .map(\.displayName)
            .sorted(using: .localizedStandard) ?? []
        guard tagNames.contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            return nil
        }

        return .tags(tagNames)
    }

    /// Find any matching StoredTag for a given list of tag names
    ///
    /// Move this to StoredTag if it's ever used outside this file in the future
    private func resolveTags(_ names: [String]?) throws -> [StoredTag] {
        guard let names else {
            return []
        }
        
        // normalize all names before continuing
        var displayByNormalized: [(String, String)] = [] // normalized, original
        
        for original in names {
            let normalized = StoredTag.normalize(original)
            let originalTrimmed = original.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !normalized.isEmpty else {
                continue
            }
            displayByNormalized.append((normalized, originalTrimmed))
        }
        
        let displayByNormalizedUnique = Dictionary(displayByNormalized,
                                                   uniquingKeysWith: { first, _ in first })
        let uniqueNormalized = Array(displayByNormalizedUnique.keys)
        
        // short circuit opportunity
        guard !uniqueNormalized.isEmpty else {
            return []
        }
        
        // search predicate for any unique normalized tag that already exists
        let predicate = #Predicate<StoredTag> { tag in
            uniqueNormalized.contains(tag.normalizedName)
        }
        
        // Now use the Predicate as the FetchDescriptor definition & try to search
        let fetchDescriptor = FetchDescriptor(predicate: predicate)
        
        let fetchedTags: [StoredTag] = try context.fetch(fetchDescriptor)

        // duplicates can exist before mergeDuplicateTags() runs (e.g. iCloud sync);
        // link only the lowest-id tag per name, the same survivor a merge keeps
        let existingTags = Dictionary(grouping: fetchedTags, by: \.normalizedName)
            .compactMap { _, tags in
                tags.min { $0.id.uuidString < $1.id.uuidString }
            }

        // track any normalized names already in the store
        let existingKeys = Set(existingTags.map(\.normalizedName))
        
        // create tags that dont exist yet
        // we could insert a new tag into an existing annotation;
        // so need to explicitly insert tags here
        var createdTags: [StoredTag] = []
                
        for (normalized, display) in displayByNormalizedUnique where !existingKeys.contains(normalized) {
            let tag = StoredTag.init(id: UUID(),
                                     displayName: display,
                                     normalizedName: normalized)
            context.insert(tag)
            createdTags.append(tag)
        }
        
        // don't context.save() here; callers will handle
        return existingTags + createdTags
    }
    
    private func fetch(by id: UUID) throws -> StoredVerseAnnotation? {
        // First, check for an existing record w/ this ID
        // Build a type-safe query expression -- this is translated into a store query (SQLite);
        //  Swift does NOT run this over in-memory objects
        let predicate = #Predicate<StoredVerseAnnotation> { annotation in
            annotation.id == id
        }
        
        // Now use the Predicate as the FetchDescriptor definition & try to search
        var fetchDescriptor = FetchDescriptor(predicate: predicate)
        fetchDescriptor.fetchLimit = 1 // stop at 1st match; IDs are unique
        
        let annotations: [StoredVerseAnnotation] = try context.fetch(fetchDescriptor)
        
        return annotations.first // can be nil if not found
    }
    
    private func fetchAll() throws -> [StoredVerseAnnotation] {
        // No predicate means we get all results
        let fetchDescriptor = FetchDescriptor<StoredVerseAnnotation>(predicate: nil)
        return try context.fetch(fetchDescriptor)
    }

    private func map(from storedVerseAnnotations: [StoredVerseAnnotation]) -> [VerseAnnotation] {
        // Map + return results
        return storedVerseAnnotations.compactMap { storedAnnotation in
            guard let content = annotationContent(from: storedAnnotation) else {
                return nil
            }

            return VerseAnnotation.init(
                id: storedAnnotation.id,
                translationID: storedAnnotation.translationID,
                bookCode: storedAnnotation.bookCode,
                chapter: storedAnnotation.chapter,
                startVerse: storedAnnotation.startVerse,
                endVerse: storedAnnotation.endVerse,
                content: content,
                createdAt: storedAnnotation.createdAt,
                updatedAt: storedAnnotation.updatedAt
            )
        }
    }
}
