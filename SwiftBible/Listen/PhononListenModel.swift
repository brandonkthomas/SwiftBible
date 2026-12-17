//
//  PhononListenModel.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-13.
//

import Foundation

/// 
struct PhononListenModel: ListenModelProviding {

    // MARK: Properties

    var isInstalled: Bool {
        modelInstaller.isInstalled
    }

    // MARK: Properties (Private)

    private let modelDownloader: URLSessionModelDownloader = .init()

    private let modelInstaller: ListenModelInstaller

    private var allVoiceFileURLs: [URL] {
        ListenVoice.allCases.compactMap { $0.fileURL }
    }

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
