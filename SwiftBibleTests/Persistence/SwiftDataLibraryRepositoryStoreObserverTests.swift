//
//  SwiftDataLibraryRepositoryStoreObserverTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-11-16.
//

import Foundation
import SwiftData
import Testing
@testable import SwiftBible

/// The repository listens for the store's write notification and runs `handleStoreChange()`.
/// The notification is posted for every store in the process, so the repository must ignore
/// stores other than its own.
///
/// Uses on-disk stores in a temporary folder: every in-memory store reports the same URL
/// (`/dev/null`), so in-memory stores can't tell each other apart.
@MainActor
struct SwiftDataLibraryRepositoryStoreObserverTests {

    /// a save from another context (as iCloud's importer does) bumps changeCount without
    /// anyone calling the repository
    @Test func saveFromAnotherContextBumpsChangeCount() async throws {
        let directoryURL = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let repository = try buildRepository(storeURL: directoryURL.appending(path: "own.store"))
        let before = repository.changeCount

        try importAnnotation(into: ModelContext(repository.container))

        // wait 1 second; having timing issues
        try await Task.sleep(for: .seconds(0.75))
        let didBump = await waitUntil { repository.changeCount > before }
        #expect(didBump)

        #expect(try repository.allAnnotations().count == 1)
    }

    /// a burst of saves (as during an iCloud sync) is handled once, and still loads all of them
    @Test func burstOfSavesBumpsChangeCountOnce() async throws {
        let directoryURL = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let repository = try buildRepository(storeURL: directoryURL.appending(path: "own.store"),
                                             storeChangeDelay: .milliseconds(500))
        let before = repository.changeCount

        let importer = ModelContext(repository.container)
        for _ in 0..<10 {
            try importAnnotation(into: importer)
        }

        let didBump = await waitUntil(timeout: .seconds(3)) { repository.changeCount > before }
        #expect(didBump)

        // long enough for a second run, if one was scheduled
        try await Task.sleep(for: .milliseconds(800))
        #expect(repository.changeCount == before + 1)
        #expect(try repository.allAnnotations().count == 10)
    }

    /// a save after a handled change is handled too
    @Test func saveAfterHandledChangeBumpsAgain() async throws {
        let directoryURL = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let repository = try buildRepository(storeURL: directoryURL.appending(path: "own.store"))
        let importer = ModelContext(repository.container)

        for _ in 0..<2 {
            let before = repository.changeCount
            try importAnnotation(into: importer)
            let didBump = await waitUntil(timeout: .seconds(3)) { repository.changeCount > before }
            #expect(didBump)
        }
    }

    /// a save to a different store file leaves this repository's changeCount alone
    @Test func savesToAnotherStoreAreIgnored() async throws {
        let directoryURL = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directoryURL) }
        let repository = try buildRepository(storeURL: directoryURL.appending(path: "own.store"))
        let otherContainer = try ModelContainer.library(configuration: ModelConfiguration(url: directoryURL.appending(path: "other.store"),
                                                                                          cloudKitDatabase: .none))
        let before = repository.changeCount

        let otherContext = ModelContext(otherContainer)
        otherContext.insert(StoredTag(id: UUID(), displayName: "Hope", normalizedName: "hope"))
        try otherContext.save()

        let didBump = await waitUntil { repository.changeCount > before }
        #expect(!didBump)
    }

    // MARK: Functions (Private)

    /// Short delay: savesToAnotherStoreAreIgnored must wait longer than it to prove anything
    private func buildRepository(storeURL: URL,
                                 storeChangeDelay: Duration = .milliseconds(50)) throws -> SwiftDataLibraryRepository {
        let modelConfiguration = ModelConfiguration(url: storeURL, cloudKitDatabase: .none)
        return try SwiftDataLibraryRepository(modelContainer: .library(configuration: modelConfiguration),
                                              storeChangeDelay: storeChangeDelay)
    }

    /// Saves one annotation without going through the repository
    private func importAnnotation(into context: ModelContext) throws {
        context.insert(StoredVerseAnnotation(id: UUID(),
                                             translationID: 111,
                                             bookCode: "JHN",
                                             chapter: 3,
                                             startVerse: 16,
                                             highlightColor: .yellow,
                                             createdAt: .now))
        try context.save()
    }

    private func makeDirectory() throws -> URL {
        let directoryURL = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        return directoryURL
    }

    /// The notification arrives on the main queue after the save returns; sleeping lets it through.
    /// Returns false if `condition` is still false after `timeout`.
    private func waitUntil(timeout: Duration = .seconds(1), _ condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return condition()
    }
}
