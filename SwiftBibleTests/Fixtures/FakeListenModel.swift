//
//  FakeListenModel.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-12-13.
//

@testable import SwiftBible

/// Stands in for `PhononListenModel` in `ListenStore` tests (step 14): no download, no Core ML.
/// Installed by default; `install` reports `progressValues`, then marks itself installed
@MainActor
final class FakeListenModel: ListenModelProviding {
    let engine: FakeSpeechEngine

    var isInstalled = true

    /// Whether the device has room for the download plus the installed model
    var hasSpaceToInstall = true

    /// Reported in order by `install(progress:)`
    var progressValues: [Double] = [0.5, 1]

    /// When true, `install(progress:)` waits after reporting progress until the test calls
    /// `finishInstall()`, so the test can see the store while it is downloading (a fixed delay
    /// can pass before a busy main actor lets the test look)
    var holdsInstall = false
    private var heldInstall: CheckedContinuation<Void, Never>?

    /// Thrown by `install(progress:)` / `loadEngine()` when set
    var installError: (any Error)?
    var loadError: (any Error)?

    private(set) var installCount = 0
    private(set) var loadCount = 0

    init(engine: FakeSpeechEngine = FakeSpeechEngine()) {
        self.engine = engine
    }

    func install(progress: @escaping @Sendable (Double) -> Void) async throws {
        installCount += 1
        for value in progressValues {
            progress(value)
        }
        if holdsInstall {
            await withCheckedContinuation { heldInstall = $0 }
        }
        if let installError {
            throw installError
        }
        isInstalled = true
    }

    /// Lets a held `install(progress:)` finish
    func finishInstall() {
        heldInstall?.resume()
        heldInstall = nil
    }

    func loadEngine() async throws -> any SpeechSynthesizing {
        loadCount += 1
        if let loadError {
            throw loadError
        }
        return engine
    }
}

/// Any error, for the fake to throw
struct FakeListenModelError: Error {}
