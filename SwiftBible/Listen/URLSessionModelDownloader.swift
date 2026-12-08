//
//  URLSessionModelDownloader.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-06.
//

import Foundation
import OSLog

/// Handles downloading Phonon model zips
nonisolated struct URLSessionModelDownloader: ListenModelDownloading {

    /// logger
    private static let logger = Logger(subsystem: "SwiftBible", category: "URLSessionModelDownloader")

    /// Downloads the model zip to a temp file and returns its URL; the caller extracts and deletes it
    func download(from url: URL,
                  progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        // URLSession handles file:// URLs too, returning a temporary copy
        let delegate = ProgressDelegate(progress: progress)
        let (tempURL, response) = try await URLSession.shared.download(from: url,
                                                                       delegate: delegate)

        // validate response; on failure, delete the saved body (e.g. a 404 HTML page)
        do {
            try Self.check(response)
        } catch {
            do {
                try FileManager.default.removeItem(at: tempURL)
            } catch {
                Self.logger.error("Failed to delete rejected download: \(error.localizedDescription)")
            }
            throw error
        }

        // move out of URLSession's temp location so the file outlives this call
        let destination = FileManager.default.temporaryDirectory
            .appending(path: "\(UUID().uuidString).zip")
        try FileManager.default.moveItem(at: tempURL, to: destination)
        return destination
    }

    /// Throws on a non-2xx HTTP reply; non-HTTP responses (file URLs) have no status and pass
    static func check(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            return
        }
        guard 200..<300 ~= http.statusCode else {
            throw ListenModelDownloadError.httpStatus(http.statusCode)
        }
    }

    /// Produce a usable fraction
    static func fraction(written: Int64,
                         expected: Int64) -> Double? {
        // dividing by 0 and/or less than 0 returns nothing
        if expected <= 0 {
            return nil
        }
        return Double(written) / Double(expected)
    }
}

/// ListenModelDownload error definitions
nonisolated enum ListenModelDownloadError: Error, Equatable {
    case httpStatus(Int)
}

/// Forwards the task's progress to the caller
private nonisolated final class ProgressDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let progress: @Sendable (Double) -> Void
    // Written once in didCreateTask, before any progress arrives.
    private var observation: NSKeyValueObservation?

    init(progress: @escaping @Sendable (Double) -> Void) {
        self.progress = progress
    }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        // observe fractionCompleted: it changes on every chunk, while completedUnitCount
        // notifies only at the start and end. Unit counts are bytes; skip reports while
        // the total size is unknown
        observation = task.progress.observe(\.fractionCompleted) { [progress] p, _ in
            if let fraction = URLSessionModelDownloader.fraction(written: p.completedUnitCount,
                                                                 expected: p.totalUnitCount) {
                progress(fraction)
            }
        }
    }
}
