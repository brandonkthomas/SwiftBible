//
//  ListenPlayButton.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-17.
//

import SwiftUI

/// Play / pause / retry button, shared by ListenPanelView and ListenCompactRowView
struct ListenPlayButton: View {

    // MARK: Properties

    /// Button width and height
    let diameter: CGFloat

    let symbolSize: CGFloat

    /// Draw download/playback progress around the edge?
    var showsProgress: Bool = false

    // MARK: Properties (Private, Environment)

    /// Read appEnvironment.readerStore environment value from current view environment
    @Environment(ReaderStore.self) private var readerStore: ReaderStore

    /// Read appEnvironment.listenStore environment value from current view environment
    @Environment(ListenStore.self) private var listenStore: ListenStore

    // MARK: Properties (Private)

    /// Triggered on button tap
    @State private var triggerHaptic: Bool = false

    // MARK: Views

    /// Single stable Button so the interactive glass effect survives state changes.
    /// Swapping distinct Buttons per state destroys the glass mid-press animation
    var body: some View {
        Button {
            performAction()
            triggerHaptic.toggle()
        } label: {
            label
                .labelStyle(.iconOnly)
                .font(.system(size: symbolSize))
                .foregroundStyle(Color.primary)
                .frame(width: diameter, height: diameter)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .overlay { progressRing }
        .sensoryFeedback(.selection, trigger: triggerHaptic)
    }

    @ViewBuilder private var label: some View {
        switch listenStore.state {
        case .downloading, .preparing:
            ProgressView()
                .controlSize(diameter > 60 ? .large : .regular)
        default:
            // One Label with a changing symbol so .replace can morph play <-> pause
            Label(title, systemImage: symbol)
                .contentTransition(.symbolEffect(.replace))
        }
    }

    @ViewBuilder private var progressRing: some View {
        if showsProgress, let progress {
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(.tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(2) // keep stroke inside the button
                .animation(.linear(duration: 0.2), value: progress)
                .allowsHitTesting(false)
        }
    }

    // MARK: Properties (Private, Computed)

    private var title: LocalizedStringKey {
        switch listenStore.state {
        case .playing: "Pause"
        case .failed: "Error"
        default: "Play"
        }
    }

    private var symbol: String {
        switch listenStore.state {
        case .playing: "pause.fill"
        case .failed: "exclamationmark.triangle.fill"
        default: "play.fill"
        }
    }

    private var isDisabled: Bool {
        switch listenStore.state {
        case .downloading, .preparing:
            true
        case .idle, .needsConstrainedDownloadConfirmation, .finished:
            readerStore.selectedRenderedPassage == nil || readerStore.selectedPassageKey == nil
        case .playing, .paused, .failed:
            false
        }
    }

    private var progress: Double? {
        switch listenStore.state {
        case .downloading(let progress): progress
        case .playing, .paused: listenStore.progress
        default: nil
        }
    }

    // MARK: Functions (Private)

    private func performAction() {
        switch listenStore.state {
        case .playing: listenStore.pause()
        case .paused: listenStore.resume()
        case .idle, .needsConstrainedDownloadConfirmation, .finished, .failed:
            listenStore.playSelectedPassage(in: readerStore)
        case .downloading, .preparing: break
        }
    }
}

extension ListenStore {

    /// Play the Reader's open chapter from the start
    func playSelectedPassage(in readerStore: ReaderStore) {
        guard let selectedPassageKey = readerStore.selectedPassageKey,
              let listenSegments = readerStore.selectedRenderedPassage?.listenSegments() else {
            return
        }
        play(segments: listenSegments,
             passage: selectedPassageKey)
    }
}

// MARK: Previews

#Preview {
    ListenPlayButton(diameter: 80, symbolSize: 32, showsProgress: true)
        .previewEnvironment()
}
