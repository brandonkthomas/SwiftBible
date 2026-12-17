//
//  PhononListenModel.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-13.
//

import Foundation
import OSLog

/// Implements ListenModelProviding; provides Phonon model installation info;
/// allows installing / loading engine
struct PhononListenModel: ListenModelProviding {

    // MARK: Properties

    /// Is the model installed?
    var isInstalled: Bool {
        modelInstaller.isInstalled
    }

    /// Do we have enough free space to install the model?
    var hasSpaceToInstall: Bool {
        let url = URL.temporaryDirectory
        do {
            let values = try url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
            guard let availableCapacity = values.volumeAvailableCapacityForImportantUsage else {
                return true // allow anyway (we may still have enough space)
            }
            return availableCapacity > ListenModelInstaller.modelEstimatedTotalDownloadSize
        } catch {
            Self.logger.error("Failed to get volume info: \(error)")
            return true // allow anyway (we may still have enough space)
        }
    }

    // MARK: Properties (Private)

    private let modelDownloader: URLSessionModelDownloader = .init()

    private let modelInstaller: ListenModelInstaller

    private var allVoiceFileURLs: [URL] {
        ListenVoice.allCases.compactMap { $0.fileURL }
    }

    private static let logger = Logger(subsystem: "SwiftBible", category: "PhononListenModel")

    // MARK: Init

    init(rootDirectory: URL = AppDirectories.listenModel) {
        self.modelInstaller = .init(rootDirectory: rootDirectory)
    }

    // MARK: Functions

    /// Ask ListenModelInstaller to install the model
    func install(progress: @escaping @Sendable (Double) -> Void) async throws {
        try await modelInstaller.install(downloader: modelDownloader,
                                         voiceFiles: allVoiceFileURLs,
                                         progress: progress)
    }

    /// Build + return PhononSpeechEngine
    func loadEngine() async throws -> any SpeechSynthesizing {
        try modelInstaller.installVoices(from: allVoiceFileURLs)
        return try await PhononSpeechEngine.load(directory: modelInstaller.modelDirectory)
    }
}
