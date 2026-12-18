//
//  ListenModeModifier.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-11-17.
//

import SwiftUI

/// Keeps Listen Mode running: alerts, Auto-Advance, and pausing/stopping playback
///
/// On ContentView rather than ListenPanelView: the platter removes the panel while collapsed or
/// while verses are selected, and playback carries on
struct ListenModeModifier: ViewModifier {

    // MARK: Properties

    /// Is Listen Mode open in the platter?
    let isActive: Bool

    // MARK: Properties (Private)

    /// Did playback fail?
    @State private var didPlayFail: Bool = false

    /// Do we need the user to confirm the download first?
    @State private var showDownloadConfirmation: Bool = false

    /// Auto-Advance in progress: loads the next chapter, then plays it
    @State private var autoAdvanceTask: Task<Void, Never>?

    // MARK: Properties (Private, Environment)

    /// Read appEnvironment.readerStore environment value from current view environment
    @Environment(ReaderStore.self) private var readerStore: ReaderStore

    /// Read appEnvironment.listenStore environment value from current view environment
    @Environment(ListenStore.self) private var listenStore: ListenStore

    /// Read appEnvironment.preferencesStore environment value from current view environment
    @Environment(PreferencesStore.self) private var preferencesStore: PreferencesStore

    /// Is SwiftBible foregrounded?
    @Environment(\.scenePhase) private var scenePhase

    // MARK: Functions (Implementations)

    func body(content: Content) -> some View {
        content
            // Error notice - failure
            .alert("Playback Failed",
                   isPresented: $didPlayFail,
                   presenting: currentFailure) { _ in
                Button("OK", role: .cancel) { }
            } message: { failure in
                failureMessage(failure)
            }
            // Error notice - Low Data Mode before download
            .alert("Confirm Download", isPresented: $showDownloadConfirmation) {
                Button("Cancel", role: .cancel) {
                    listenStore.stop()
                }
                Button("Download Now") {
                    listenStore.confirmDownload()
                    listenStore.playSelectedPassage(in: readerStore)
                }
            } message: {
                let size = ListenModelInstaller.modelArchiveSize.formatted(.byteCount(style: .file))
                Text("Low Data Mode is enabled for the current network connection. Would you like to download Listen voices (about \(size)) now?")
            }
            // Alert triggers + Auto-Advance
            .onChange(of: listenStore.state) { oldValue, newValue in
                if case .failed = newValue {
                    didPlayFail = true
                } else if case .needsConstrainedDownloadConfirmation = newValue {
                    showDownloadConfirmation = true
                } else if oldValue == .playing, newValue == .finished,
                          preferencesStore.listenAutoAdvanceChapter == true {
                    autoAdvanceTask?.cancel()
                    autoAdvanceTask = Task {
                        let finishedPassageKey = readerStore.selectedPassageKey
                        await readerStore.selectAdjacentChapter(.next)
                        // Listen may have been closed while the chapter loaded, and the last chapter
                        //   has no next one (don't replay it forever)
                        guard !Task.isCancelled,
                              readerStore.selectedPassageKey != finishedPassageKey else { return }
                        listenStore.playSelectedPassage(in: readerStore)
                    }
                }
            }
            // ReaderStore selection change trigger
            .onChange(of: readerStore.selectedPassageKey) { _, newValue in
                guard let newValue else { return }
                listenStore.readerSelected(newValue)
            }
            // App is closed
            .onChange(of: scenePhase) {
                if scenePhase != .active {
                    listenStore.pause()
                }
            }
            // Opened: push voice/rate preferences into ListenStore; closed: stop
            .onChange(of: isActive) {
                if isActive {
                    listenStore.setVoice(preferencesStore.listenVoice)
                    listenStore.setRate(preferencesStore.listenRate)
                } else {
                    autoAdvanceTask?.cancel()
                    listenStore.stop()
                }
            }
            .onChange(of: preferencesStore.listenVoice) { _, newValue in
                listenStore.setVoice(newValue)
            }
            .onChange(of: preferencesStore.listenRate) { _, newValue in
                listenStore.setRate(newValue)
            }
    }

    // MARK: Properties (Private, Computed)

    /// Current failure, if any (drives alert message)
    private var currentFailure: ListenStore.ListenFailure? {
        if case .failed(let failure) = listenStore.state { failure } else { nil }
    }

    @ViewBuilder private func failureMessage(_ failure: ListenStore.ListenFailure) -> some View {
        switch failure {
        case .downloadFailed:
            Text("Listen Mode ran into an unexpected issue while downloading voices. Please try again later.")
        case .needsFreeStorageSpace:
            Text("More free storage space (about 500 MB) is required to download one-time support for Listen Mode voices.")
        case .offline:
            Text("An Internet connection is required to download one-time support for Listen Mode voices.")
        case .loadFailed:
            Text("Listen Mode ran into an unexpected issue. Please try again later.")
        }
    }
}

extension View {
    /// See ListenModeModifier
    func listenMode(isActive: Bool) -> some View {
        modifier(ListenModeModifier(isActive: isActive))
    }
}
