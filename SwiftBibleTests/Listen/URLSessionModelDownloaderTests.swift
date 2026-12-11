//
//  URLSessionModelDownloaderTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-06.
//

import Foundation
import Testing
@testable import SwiftBible

struct URLSessionModelDownloaderTests {

    /// The downloaded file has the source's bytes; caller deletes it afterward
    @Test func downloadReturnsFileWithSameBytes() async throws {
        let fileManager = FileManager.default
        let source = fileManager.temporaryDirectory.appending(path: "\(UUID().uuidString).zip")
        try ZipFixtures.modelBundle.write(to: source)
        defer { try? fileManager.removeItem(at: source) }

        let downloaded = try await URLSessionModelDownloader().download(from: source) { _ in }
        defer { try? fileManager.removeItem(at: downloaded) }

        #expect(downloaded != source)
        #expect(try Data(contentsOf: downloaded) == ZipFixtures.modelBundle)
    }

    /// GitHub answers a missing release with 404 and an HTML page; that page must not be treated
    /// as the model zip. Any 2xx is fine, and a non-HTTP response (file URLs) has no status
    @Test func checkRejectsNonSuccessStatus() throws {
        let url = ListenModelInstaller.modelArchiveURL
        func response(_ status: Int) -> HTTPURLResponse {
            HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)!
        }

        #expect(throws: ListenModelDownloadError.httpStatus(404)) {
            try URLSessionModelDownloader.check(response(404))
        }
        #expect(throws: ListenModelDownloadError.httpStatus(500)) {
            try URLSessionModelDownloader.check(response(500))
        }
        try URLSessionModelDownloader.check(response(200))
        try URLSessionModelDownloader.check(URLResponse(url: url, mimeType: nil,
                                                        expectedContentLength: 0, textEncodingName: nil))
    }

    /// Bytes written / bytes expected; when the server doesn't send a size, URLSession reports
    /// -1 (`NSURLSessionTransferSizeUnknown`), and there is no fraction to show
    @Test func progressFractionFromBytes() {
        #expect(URLSessionModelDownloader.fraction(written: 50, expected: 200) == 0.25)
        #expect(URLSessionModelDownloader.fraction(written: 200, expected: 200) == 1)
        #expect(URLSessionModelDownloader.fraction(written: 50, expected: NSURLSessionTransferSizeUnknown) == nil)
        #expect(URLSessionModelDownloader.fraction(written: 0, expected: 0) == nil)
    }
}
