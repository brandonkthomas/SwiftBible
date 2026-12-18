//
//  ListenModelInstaller.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-06.
//

import Foundation
import OSLog
import PhononTTS

nonisolated struct ListenModelInstaller {

    // MARK: Properties (Static/Computed)

    /// Fixed model version to download
    static let modelVersion: String = "0.7.1"

    /// Fixed model archive version to download from GitHub
    static let modelArchiveURL: URL = URL(string:"https://github.com/gradium-ai/xn-ptts/releases/download/v0.7.1/phonon-31m-en-coreml.zip")!

    /// Fixed model archive size (bytes) for v0.7.1 from GH link
    static let modelArchiveSize: Int64 = 137_300_950

    /// Estimated model size when downloading (zip + extract) in bytes;
    /// used to enforce free disk space check before downloading
    static let modelEstimatedTotalDownloadSize: Int = 500_000_000

    /// Resolved directory for current model version
    var modelDirectory: URL {
        rootDirectory
            .appending(path: Self.modelVersion, directoryHint: .isDirectory)
    }

    /// Resolved directory for current model's voices
    var modelVoiceDirectory: URL {
        modelDirectory
            .appending(path: "voices", directoryHint: .isDirectory)
    }

    /// Is the current model version already installed?
    var isInstalled: Bool {
        PhononModels.isInstalled(at: modelDirectory)
    }

    // MARK: Properties (Private)

    /// Defaults to AppDirectories.listenModel
    private let rootDirectory: URL

    /// logger
    private static let logger = Logger(subsystem: "SwiftBible", category: "ListenModelInstaller")

    // MARK: Init

    init(rootDirectory: URL = AppDirectories.listenModel) {
        self.rootDirectory = rootDirectory
    }

    // MARK: Functions

    /// Delete all old versions
    func removeOldVersions() throws {
        let fileManager = FileManager.default

        // Ensure the folder exists
        guard fileManager.fileExists(atPath: rootDirectory.path(percentEncoded: false)) else {
            return
        }

        // Collect all subpaths
        let rootDirectorySubpaths = try fileManager.contentsOfDirectory(at: rootDirectory,
                                                                        includingPropertiesForKeys: nil,
                                                                        options: [])

        // Remove all directories except current version
        for subpath in rootDirectorySubpaths {
            guard subpath.lastPathComponent != Self.modelVersion else { continue }
            try fileManager.removeItem(at: subpath)
        }
    }

    /// Install a given Phonon zip onto disk + its voices
    func install(fromArchive zipURL: URL,
                 voiceFiles: [URL]) throws {
        // only install if we're not already installed
        guard !self.isInstalled else {
            return
        }

        let fileManager = FileManager.default

        // create a unique temp directory for extraction
        let tempDirectory = fileManager.temporaryDirectory
            .appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try fileManager.createDirectory(at: tempDirectory,
                                        withIntermediateDirectories: true)

        // defer temp dir deletion
        defer {
            do {
                try self.removeOldVersions()
            } catch {
                Self.logger.error("Failed to delete old model versions: \(error.localizedDescription)")
            }

            do {
                try fileManager.removeItem(at: tempDirectory)
            } catch {
                Self.logger.error("Failed to delete temp dir: \(error.localizedDescription)")
            }
        }

        // extract zip to tempDirectory
        try ZipExtractor.extract(zipAt: zipURL,
                                 to: tempDirectory)

        // install using PhononTTS package
        // the ZIP wraps the bundle in phonon-31m-en/
        let bundleDirectory = tempDirectory.appending(path: "phonon-31m-en",
                                           directoryHint: .isDirectory)
        try PhononModels.install(bundled: bundleDirectory,
                                 to: modelDirectory)

        // we installed the model; mark it as excluded-from-backup
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var url = rootDirectory
        try url.setResourceValues(values)

        // finally, install voices
        try self.installVoices(from: voiceFiles)
    }

    /// Download model archive, install it, and delete download
    ///
    /// `@concurrent` keeps download/unzip off caller's actor; otherwise nonisolated async func
    /// would run on main actor when called from it
    @concurrent
    func install(downloader: some ListenModelDownloading,
                 voiceFiles: [URL],
                 progress: @escaping @Sendable (Double) -> Void) async throws {
        // try to download model from GitHub
        let downloadedPath = try await downloader.download(from: Self.modelArchiveURL,
                                                           progress: progress)

        // delete the downloaded archive whether install succeeds or fails
        defer {
            do {
                try FileManager.default.removeItem(at: downloadedPath)
            } catch {
                Self.logger.error("Failed to delete downloaded archive: \(error.localizedDescription)")
            }
        }

        try self.install(fromArchive: downloadedPath,
                         voiceFiles: voiceFiles)
    }

    /// Install our custom voices
    func installVoices(from voiceFiles: [URL]) throws {
        let fileManager = FileManager.default

        // Ensure voices/ exists
        try fileManager.createDirectory(at: modelVoiceDirectory,
                                        withIntermediateDirectories: true)

        for voiceFile in voiceFiles {
            let destination = modelVoiceDirectory.appending(path: voiceFile.lastPathComponent)

            // Leave already installed voices alone
            guard !fileManager.fileExists(atPath: destination.path(percentEncoded: false)) else { continue }

            try fileManager.copyItem(at: voiceFile, to: destination)
        }
    }
}
