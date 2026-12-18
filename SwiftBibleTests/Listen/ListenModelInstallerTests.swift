//
//  ListenModelInstallerTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-05.
//

import Foundation
import Testing
@testable import SwiftBible

struct ListenModelInstallerTests {

    /// Runs `check` with a new, empty temporary folder, then deletes it
    private func withTemporaryFolder(_ check: (URL) throws -> Void) throws {
        let fileManager = FileManager.default
        let temp = fileManager.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try fileManager.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: temp) }

        try check(temp)
    }

    private func names(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).sorted()
    }

    // MARK: Model Folder

    /// Each Phonon version gets its own folder, so a package update downloads a matching model
    @Test func modelDirectoryIsNamedForVersion() {
        let installer = ListenModelInstaller(rootDirectory: URL(filePath: "/tmp/ListenModel", directoryHint: .isDirectory))

        #expect(ListenModelInstaller.modelVersion == "0.7.1")
        #expect(installer.modelDirectory.path(percentEncoded: false) == "/tmp/ListenModel/0.7.1/")
    }

    /// Everything in the root except the current version's folder is deleted:
    /// the old 0.6.0 model and a leftover download
    @Test func removeOldVersionsKeepsCurrentVersion() throws {
        try withTemporaryFolder { root in
            let fileManager = FileManager.default
            for folder in ["0.6.0", "0.7.1"] {
                let url = root.appending(path: folder, directoryHint: .isDirectory)
                try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
                try Data("model".utf8).write(to: url.appending(path: "model.bin"))
            }
            try Data("zip".utf8).write(to: root.appending(path: "leftover.zip"))

            try ListenModelInstaller(rootDirectory: root).removeOldVersions()

            #expect(try names(in: root) == ["0.7.1"])
            #expect(try names(in: root.appending(path: "0.7.1", directoryHint: .isDirectory)) == ["model.bin"])
        }
    }

    /// After an app update, the old model is still there but the new one hasn't downloaded yet
    /// (the user may never open Listen Mode again); the old 325 MB folder still goes
    @Test func removeOldVersionsBeforeCurrentIsInstalled() throws {
        try withTemporaryFolder { root in
            let old = root.appending(path: "0.6.0", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: old, withIntermediateDirectories: true)
            try Data("model".utf8).write(to: old.appending(path: "model.bin"))

            try ListenModelInstaller(rootDirectory: root).removeOldVersions()

            #expect(try names(in: root).isEmpty)
        }
    }

    /// On first launch the root folder does not exist yet; that is not an error
    @Test func removeOldVersionsWithoutRootDoesNothing() throws {
        try withTemporaryFolder { temp in
            let missing = temp.appending(path: "ListenModel", directoryHint: .isDirectory)

            try ListenModelInstaller(rootDirectory: missing).removeOldVersions()

            #expect(try names(in: temp).isEmpty)
        }
    }

    // MARK: Voices

    /// Writes one small file per name into <temp>/Bundle/ (stand-ins for the app's bundled
    /// .safetensors voices) and returns their URLs
    private func bundledVoices(_ contents: [String: String], in temp: URL) throws -> [URL] {
        let bundle = temp.appending(path: "Bundle", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
        return try contents.keys.sorted().map { name in
            let url = bundle.appending(path: name)
            try Data(contents[name]!.utf8).write(to: url)
            return url
        }
    }

    /// <temp>/ListenModel/0.7.1/voices/
    private func voicesFolder(in temp: URL) -> URL {
        temp.appending(path: "ListenModel/0.7.1/voices", directoryHint: .isDirectory)
    }

    /// The model ships with its own voice; the app's voices are added next to it
    @Test func installVoicesCopiesMissingFiles() throws {
        try withTemporaryFolder { temp in
            let voices = voicesFolder(in: temp)
            try FileManager.default.createDirectory(at: voices, withIntermediateDirectories: true)
            try Data("model voice".utf8).write(to: voices.appending(path: "Default.safetensors"))
            let bundled = try bundledVoices(["Martha.safetensors": "martha", "Paul.safetensors": "paul"], in: temp)
            let installer = ListenModelInstaller(rootDirectory: temp.appending(path: "ListenModel", directoryHint: .isDirectory))

            try installer.installVoices(from: bundled)

            #expect(try names(in: voices) == ["Default.safetensors", "Martha.safetensors", "Paul.safetensors"])
            #expect(try Data(contentsOf: voices.appending(path: "Paul.safetensors")) == Data("paul".utf8))
        }
    }

    /// A voice file that is already installed is not copied again or replaced
    @Test func installVoicesLeavesExistingFilesAlone() throws {
        try withTemporaryFolder { temp in
            let voices = voicesFolder(in: temp)
            try FileManager.default.createDirectory(at: voices, withIntermediateDirectories: true)
            try Data("installed".utf8).write(to: voices.appending(path: "Paul.safetensors"))
            let bundled = try bundledVoices(["Paul.safetensors": "bundled"], in: temp)
            let installer = ListenModelInstaller(rootDirectory: temp.appending(path: "ListenModel", directoryHint: .isDirectory))

            try installer.installVoices(from: bundled)

            #expect(try Data(contentsOf: voices.appending(path: "Paul.safetensors")) == Data("installed".utf8))
        }
    }

    /// When the model folder has no voices/ folder yet, it is created
    @Test func installVoicesCreatesVoicesFolder() throws {
        try withTemporaryFolder { temp in
            let bundled = try bundledVoices(["Sophie.safetensors": "sophie"], in: temp)
            let installer = ListenModelInstaller(rootDirectory: temp.appending(path: "ListenModel", directoryHint: .isDirectory))

            try installer.installVoices(from: bundled)

            #expect(try names(in: voicesFolder(in: temp)) == ["Sophie.safetensors"])
        }
    }

    // MARK: Installing from the Archive

    /// Writes `zip` to <temp>/archive.zip and returns its URL
    private func archive(_ zip: Data, in temp: URL) throws -> URL {
        let url = temp.appending(path: "archive.zip")
        try zip.write(to: url)
        return url
    }

    /// The archive's phonon-31m-en/ folder becomes ListenModel/0.7.1/, the app's voices are
    /// added next to the model's own, and nothing else is left in ListenModel/
    @Test func installFromArchiveInstallsModelAndVoices() throws {
        try withTemporaryFolder { temp in
            let root = temp.appending(path: "ListenModel", directoryHint: .isDirectory)
            let installer = ListenModelInstaller(rootDirectory: root)
            let zipURL = try archive(ZipFixtures.modelBundle, in: temp)
            let bundled = try bundledVoices(["Paul.safetensors": "paul"], in: temp)
            #expect(!installer.isInstalled)

            try installer.install(fromArchive: zipURL, voiceFiles: bundled)

            #expect(installer.isInstalled)
            #expect(try names(in: root) == ["0.7.1"])
            #expect(try names(in: voicesFolder(in: temp)) == ["Default.safetensors", "Paul.safetensors"])
            #expect(try Data(contentsOf: installer.modelDirectory.appending(path: "model.bin")) == Data("model".utf8))
        }
    }

    /// A successful install deletes the previous version's model
    @Test func installFromArchiveRemovesOldVersion() throws {
        try withTemporaryFolder { temp in
            let root = temp.appending(path: "ListenModel", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: root.appending(path: "0.6.0", directoryHint: .isDirectory),
                                                    withIntermediateDirectories: true)
            let zipURL = try archive(ZipFixtures.modelBundle, in: temp)

            try ListenModelInstaller(rootDirectory: root).install(fromArchive: zipURL, voiceFiles: [])

            #expect(try names(in: root) == ["0.7.1"])
        }
    }

    // MARK: Step 21c

    /// ListenModel/ can be downloaded again, so it stays out of device and iCloud backups.
    /// The flag goes on ListenModel/ itself, because removeOldVersions() keeps that folder and
    /// replaces the version folders inside it
    @Test func installFromArchiveExcludesModelFromBackup() throws {
        try withTemporaryFolder { temp in
            let root = temp.appending(path: "ListenModel", directoryHint: .isDirectory)
            let zipURL = try archive(ZipFixtures.modelBundle, in: temp)

            try ListenModelInstaller(rootDirectory: root).install(fromArchive: zipURL, voiceFiles: [])

            let values = try root.resourceValues(forKeys: [.isExcludedFromBackupKey])
            #expect(values.isExcludedFromBackup == true)
        }
    }

    /// An archive without phonon-31m-en/bundle.json fails, and leaves no model and no
    /// extracted files behind in ListenModel/
    @Test func failedInstallLeavesNothingBehind() throws {
        try withTemporaryFolder { temp in
            let root = temp.appending(path: "ListenModel", directoryHint: .isDirectory)
            let installer = ListenModelInstaller(rootDirectory: root)
            let zipURL = try archive(ZipFixtures.threeFiles, in: temp)

            #expect(throws: (any Error).self) {
                try installer.install(fromArchive: zipURL, voiceFiles: [])
            }

            #expect(!installer.isInstalled)
            let leftovers = FileManager.default.fileExists(atPath: root.path(percentEncoded: false)) ? try names(in: root) : []
            #expect(leftovers.isEmpty)
        }
    }

    // MARK: Downloading

    /// What the fake downloader saw; written by the fake, read by the test after `install` returns
    private final class DownloadRecord: @unchecked Sendable {
        var requestedURL: URL?
        var downloadedFile: URL?
        var progress: [Double] = []
        var ranOnMainThread: Bool?
    }

    private struct FakeDownloadError: Error, Equatable {}

    /// Writes `archive` to <folder>/download.zip and returns it, reporting 50% then 100%;
    /// throws `FakeDownloadError` when `archive` is nil
    private struct FakeModelDownloader: ListenModelDownloading {
        let archive: Data?
        let folder: URL
        let record: DownloadRecord

        func download(from url: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
            record.requestedURL = url
            record.ranOnMainThread = isMainThread()
            guard let archive else { throw FakeDownloadError() }

            let file = folder.appending(path: "download.zip")
            try archive.write(to: file)
            record.downloadedFile = file
            progress(0.5)
            progress(1)
            return file
        }

        /// `Thread.isMainThread` can't be read directly in an async function
        private func isMainThread() -> Bool { Thread.isMainThread }
    }

    /// Async version of `withTemporaryFolder`
    private func withTemporaryFolder(_ check: (URL) async throws -> Void) async throws {
        let fileManager = FileManager.default
        let temp = fileManager.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try fileManager.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fileManager.removeItem(at: temp) }

        try await check(temp)
    }

    /// The model archive for Phonon 0.7.1 is downloaded, installed, and the download deleted;
    /// progress from the downloader reaches the caller
    @Test func installDownloadsArchiveThenInstalls() async throws {
        try await withTemporaryFolder { temp in
            let record = DownloadRecord()
            let progress = DownloadRecord()
            let installer = ListenModelInstaller(rootDirectory: temp.appending(path: "ListenModel", directoryHint: .isDirectory))
            let downloader = FakeModelDownloader(archive: ZipFixtures.modelBundle, folder: temp, record: record)

            try await installer.install(downloader: downloader, voiceFiles: []) { progress.progress.append($0) }

            #expect(ListenModelInstaller.modelArchiveURL.absoluteString
                    == "https://github.com/gradium-ai/xn-ptts/releases/download/v0.7.1/phonon-31m-en-coreml.zip")
            #expect(record.requestedURL == ListenModelInstaller.modelArchiveURL)
            #expect(installer.isInstalled)
            #expect(progress.progress == [0.5, 1])
            let downloadedFile = try #require(record.downloadedFile)
            #expect(!fileExists(downloadedFile))
        }
    }

    /// The downloader's error reaches the caller, and nothing is installed
    @Test func failedDownloadInstallsNothing() async throws {
        try await withTemporaryFolder { temp in
            let installer = ListenModelInstaller(rootDirectory: temp.appending(path: "ListenModel", directoryHint: .isDirectory))
            let downloader = FakeModelDownloader(archive: nil, folder: temp, record: DownloadRecord())

            await #expect(throws: FakeDownloadError()) {
                try await installer.install(downloader: downloader, voiceFiles: []) { _ in }
            }

            #expect(!installer.isInstalled)
        }
    }

    /// The download is deleted even when installing it fails (325 MB must not stay behind)
    @Test func failedInstallStillDeletesDownload() async throws {
        try await withTemporaryFolder { temp in
            let record = DownloadRecord()
            let installer = ListenModelInstaller(rootDirectory: temp.appending(path: "ListenModel", directoryHint: .isDirectory))
            let downloader = FakeModelDownloader(archive: ZipFixtures.threeFiles, folder: temp, record: record)

            await #expect(throws: (any Error).self) {
                try await installer.install(downloader: downloader, voiceFiles: []) { _ in }
            }

            let downloadedFile = try #require(record.downloadedFile)
            #expect(!fileExists(downloadedFile))
        }
    }

    /// Unzipping 325 MB must not block the UI: called from the main actor, the work runs elsewhere
    @MainActor
    @Test func installRunsOffMainThread() async throws {
        try await withTemporaryFolder { temp in
            let record = DownloadRecord()
            let installer = ListenModelInstaller(rootDirectory: temp.appending(path: "ListenModel", directoryHint: .isDirectory))
            let downloader = FakeModelDownloader(archive: ZipFixtures.modelBundle, folder: temp, record: record)

            try await installer.install(downloader: downloader, voiceFiles: []) { _ in }

            #expect(record.ranOnMainThread == false)
        }
    }

    private func fileExists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }
}
