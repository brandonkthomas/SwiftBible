//
//  ListenModelDownloading.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-06.
//

import Foundation

nonisolated protocol ListenModelDownloading: Sendable {
    func download(from url: URL,
                  progress: @escaping @Sendable (Double) -> Void) async throws -> URL
}
