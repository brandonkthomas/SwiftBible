//
//  PhononListenModelTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-13.
//

import Foundation
import Testing
@testable import SwiftBible

/// The real model: only the no-download paths are unit tested (a full install is 137 MB)
@MainActor
struct PhononListenModelTests {

    // MARK: Step 14a

    /// An empty folder holds no model
    @Test func emptyDirectoryIsNotInstalled() {
        let rootDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)

        #expect(!PhononListenModel(rootDirectory: rootDirectory).isInstalled)
    }

    /// Loading without an installed model fails with an error instead of crashing
    @Test func loadWithoutModelThrows() async throws {
        let rootDirectory = FileManager.default.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: rootDirectory) }
        let model = PhononListenModel(rootDirectory: rootDirectory)

        await #expect(throws: (any Error).self) {
            _ = try await model.loadEngine()
        }
    }

    /// `ListenStore` holds whichever model it is given through the protocol
    @Test func fakeAndRealShareTheProtocol() {
        let models: [any ListenModelProviding] = [
            FakeListenModel(),
            PhononListenModel(rootDirectory: FileManager.default.temporaryDirectory
                .appending(path: UUID().uuidString, directoryHint: .isDirectory))
        ]

        #expect(models.map(\.isInstalled) == [true, false])
    }

    // MARK: Step 14f

    /// The zip (137,300,950 bytes) and the extracted model (325 MB) are on disk together during
    /// install, so the required space covers both. Compared in bytes, the unit of
    /// `volumeAvailableCapacityForImportantUsage`: a size written in MB (500) fails here
    @Test func requiredSpaceCoversDownloadAndInstall() {
        #expect(ListenModelInstaller.modelEstimatedTotalDownloadSize >= 137_300_950 + 325_000_000)
    }
}
