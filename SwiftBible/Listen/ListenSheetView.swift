//
//  ListenSheetView.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-16.
//

import SwiftUI

struct ListenSheetView: View {

    // MARK: Properties (Private, Environment)

    /// Read appEnvironment.readerStore environment value from current view environment
    @Environment(ReaderStore.self) private var readerStore: ReaderStore

    /// Read appEnvironment.listenStore environment value from current view environment
    @Environment(ListenStore.self) private var listenStore: ListenStore

    /// for sheet close button / dismiss after selection
    @Environment(\.dismiss) private var dismissSheet

    // MARK: Properties (Private)

    /// Did playback fail?
    @State private var didPlayFail: Bool = false

    // MARK: Views

    var body: some View {
        NavigationStack {
            Group {
                switch listenStore.state {
                case .downloading(let progress):
                    progressButton(progress: progress)
                case .preparing:
                    progressButton(progress: nil)
                case .idle,
                     .needsConstrainedDownloadConfirmation,
                     .finished:
                    playButton
                        .disabled(readerStore.selectedRenderedPassage == nil
                                  || readerStore.selectedPassageKey == nil)
                case .playing:
                    pauseButton
                case .paused:
                    resumeButton
                case .failed(let failure):
                    errorButton(failure)
                }
            }
            // Button
            .buttonStyle(.automatic)
            .glassEffect(.clear.interactive(), in: .circle)
            .frame(width: 80, height: 80)
            // Title
            .navigationTitle("Listen")
            .navigationBarTitleDisplayMode(.inline)
            // Close button
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        dismissSheet()
                    }
                }
            }
            // Alert trigger
            .onChange(of: listenStore.state) { _, newValue in
                if case .failed = newValue {
                    didPlayFail = true
                }
            }
            // ReaderStore selection change trigger
            .onChange(of: readerStore.selectedPassageKey) { _, newValue in
                guard let newValue else { return }
                listenStore.readerSelected(newValue)
            }
        }
        .presentationDetents([.fraction(0.35)])
        .presentationDragIndicator(.visible)
        .presentationBackgroundInteraction(.enabled)
    }

    // MARK: Views (Private Buttons)

    private var playButton: some View {
        Button {
            startPlayback()
        } label: {
            Label("Play", systemImage: "play.fill")
                .listenSheetBigButtonLabelAttributes()
        }
    }

    private var resumeButton: some View {
        Button {
            listenStore.resume()
        } label: {
            Label("Play", systemImage: "play.fill")
                .listenSheetBigButtonLabelAttributes()
        }
    }

    private var pauseButton: some View {
        Button {
            listenStore.pause()
        } label: {
            Label("Pause", systemImage: "pause.fill")
                .listenSheetBigButtonLabelAttributes()
        }
    }

    private func progressButton(progress: Double?) -> some View {
        Button {
        } label: {
            ProgressView()
                .listenSheetBigButtonLabelAttributes()
                .controlSize(.large)
        }
        .disabled(true)
        .overlay {
            if let progress {
                Circle()
                    .trim(from: 0, to: min(max(progress, 0), 1))
                    .stroke(.tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .padding(2) // keep stroke inside the 80pt frame
                    .animation(.linear(duration: 0.2), value: progress)
            }
        }
    }

    private func errorButton(_ failure: ListenStore.ListenFailure) -> some View {
        Button {
            startPlayback()
        } label: {
            Label("Error", systemImage: "exclamationmark.triangle.fill")
                .listenSheetBigButtonLabelAttributes()
        }
        // Error notices
        .alert("Playback Failed",
               isPresented: $didPlayFail) {
            Button("OK", role: .cancel) { }
        } message: {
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

    // MARK: Functions

    private func startPlayback() {
        guard let selectedPassageKey = readerStore.selectedPassageKey,
              let listenSegments = readerStore.selectedRenderedPassage?.listenSegments() else {
            return
        }
        listenStore.play(segments: listenSegments,
                         passage: selectedPassageKey)
    }
}

/// Common modifier group
private struct ListenSheetBigButtonModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .labelStyle(.iconOnly)
            .frame(width: 80, height: 80)
            .foregroundStyle(Color.primary)
            .font(.system(size: 32))
    }
}
private extension View {
    func listenSheetBigButtonLabelAttributes() -> some View {
        modifier(ListenSheetBigButtonModifier())
    }
}

// MARK: Previews

#Preview {
    Color.clear
        .sheet(isPresented: .constant(true)) {
            ListenSheetView()
        }
        .previewEnvironment()
}
