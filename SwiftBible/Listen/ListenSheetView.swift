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

    /// Read appEnvironment.preferencesStore environment value from current view environment
    @Environment(PreferencesStore.self) private var preferencesStore: PreferencesStore

    /// What's our current configured theme?
    @Environment(\.readerTheme) private var readerTheme

    /// for sheet close button / dismiss after selection
    @Environment(\.dismiss) private var dismissSheet

    /// Is SwiftBible foregrounded?
    @Environment(\.scenePhase) private var scenePhase

    // MARK: Properties (Private)

    /// Did playback fail?
    @State private var didPlayFail: Bool = false

    /// Do we need the user to confirm the download first?
    @State private var showDownloadConfirmation: Bool = false

    /// How large is the download we need to make?
    @State private var downloadSizeBytes: Int64?

    private var formattedDownloadSize: String {
        ByteCountFormatter.string(fromByteCount: downloadSizeBytes ?? 180_000_000, // fallback to ~180MB
                                  countStyle: .file) // unit included
    }

    /// Triggered on button tap
    @State private var triggerHaptic: Bool = false

    /// Speaking rate popover visibility
    @State private var isRatePopoverPresented: Bool = false

    // MARK: Element Sizes

    private static let chevronSymbolBaseSize: CGFloat = 28
    private static let labelFontBaseSize: CGFloat = 16
    private static let labelFontBaseSize2: CGFloat = 14

    @ScaledMetric(relativeTo: .body) private var scaledChevronSymbolSize = Self.chevronSymbolBaseSize
    @ScaledMetric(relativeTo: .body) private var scaledLabelFontSize = Self.labelFontBaseSize
    @ScaledMetric(relativeTo: .body) private var scaledLabelFontSize2 = Self.labelFontBaseSize2

    private var chevronSymbolSize: CGFloat {
        ScaledMetricLimit.capped(scaledChevronSymbolSize, base: Self.chevronSymbolBaseSize)
    }

    private var labelFontSize: CGFloat {
        ScaledMetricLimit.capped(scaledLabelFontSize, base: Self.labelFontBaseSize)
    }

    private var labelFontSize2: CGFloat {
        ScaledMetricLimit.capped(scaledLabelFontSize2, base: Self.labelFontBaseSize2)
    }

    @ScaledMetric(relativeTo: .body) private var frameSize18: CGFloat = 18
    @ScaledMetric(relativeTo: .body) private var frameSize26: CGFloat = 26
    @ScaledMetric(relativeTo: .body) private var frameSize32: CGFloat = 32

    // MARK: Views

    /// Primary view
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                // Prev/PlayPause/Next buttons
                HStack(spacing: 24) {
                    // Prev chapter button
                    prevButton

                    // Center Play/Pause button
                    centerButton

                    // Next chapter button
                    nextButton
                }
                // trigger slight haptic feedback on tap
                .sensoryFeedback(.selection, trigger: triggerHaptic)

                // Passage Title / State texts
                VStack(spacing: 8) {
                    // Text (Title)
                    if let selectedBook = readerStore.selectedBook {
                        Text(verbatim: "\(selectedBook.displayName) \(readerStore.selectedChapter?.displayName ?? "")")
                            .lineLimit(1)
                            .font(readerTheme.font(fixedSize: labelFontSize, weight: .medium))
                    }

                    // Text (State)
                    HStack(spacing: 16) {
                        if let secondsLeft = listenStore.secondsLeft {
                            // let duration = Duration.seconds(secondsLeft)
                            //     .formatted(.time(pattern: .minuteSecond))
                            // Text("–\(duration)")
                            //     .monospacedDigit()

                            // Round up to whole minutes, minimum 1 (e.g. "~2 min")
                            // Preferred as the calculation is very inaccurate/jumps around
                            let minutesLeft = max(1, Int((secondsLeft / 60).rounded(.up)))
                            Text("~\(minutesLeft) min remaining")
                                .monospacedDigit()
                        } else {
                            Text("Not Playing")
                        }
                    }
                    .font(readerTheme.font(fixedSize: labelFontSize2, weight: .regular))
                }

                // Actions
                HStack(spacing: 32) {
                    autoAdvanceMenu
                    autoScrollMenu
                    voiceMenu
                    rateButton
                }
            }
            // Monochrome accent (menu labels, checkmarks, progress ring)
            .tint(.primary)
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
                    startPlayback()
                }
            } message: {
                let size = ListenModelInstaller.modelArchiveSize.formatted(.byteCount(style: .file))
                Text("Low Data Mode is enabled for the current network connection. Would you like to download Listen voices (about \(size)) now?")
            }
            // Alert triggers
            .onChange(of: listenStore.state) { oldValue, newValue in
                if case .failed = newValue {
                    didPlayFail = true
                } else if case .needsConstrainedDownloadConfirmation = newValue {
                    showDownloadConfirmation = true
                } else if oldValue == .playing, newValue == .finished,
                          preferencesStore.listenAutoAdvanceChapter == true {
                    Task {
                        await readerStore.selectAdjacentChapter(.next)
                        startPlayback()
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
            // Push voice/rate preferences into ListenStore
            .task {
                listenStore.setVoice(preferencesStore.listenVoice)
                listenStore.setRate(preferencesStore.listenRate)
            }
            .onChange(of: preferencesStore.listenVoice) { _, newValue in
                listenStore.setVoice(newValue)
            }
            .onChange(of: preferencesStore.listenRate) { _, newValue in
                listenStore.setRate(newValue)
            }
        }
        // Sheet
        .presentationDetents([.fraction(0.35)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color(.systemBackground)) // no glass
        .presentationBackgroundInteraction(.enabled)
    }

    // MARK: Views (Actions)

    private var autoAdvanceMenu: some View {
        @Bindable var prefStore = preferencesStore
        let title: LocalizedStringKey = "Auto-Advance Chapter"
        return Menu {
            // Toggles (not an inline Picker) so the Section header renders as the menu title
            Section(title) {
                Toggle("On", isOn: selectionBinding($prefStore.listenAutoAdvanceChapter,
                                                    equals: true))
                Toggle("Off", isOn: selectionBinding($prefStore.listenAutoAdvanceChapter,
                                                     equals: false))
            }
        } label: {
            Label(title,
                  systemImage: prefStore.listenAutoAdvanceChapter
                  ? "arrowshape.bounce.forward.fill"
                  : "arrowshape.bounce.forward")
            .actionLabelStyle(iconSize: frameSize18 * 1.25, frameSize: max(32, frameSize26))
        }
    }

    private var autoScrollMenu: some View {
        @Bindable var prefStore = preferencesStore
        let title: LocalizedStringKey = "Auto-Scroll"
        return Menu {
            // Toggles (not an inline Picker) so the Section header renders as the menu title
            Section(title) {
                Toggle("On", isOn: selectionBinding($prefStore.listenAutoScroll,
                                                    equals: true))
                Toggle("Off", isOn: selectionBinding($prefStore.listenAutoScroll,
                                                     equals: false))
            }
        } label: {
            Label(title,
                  systemImage: prefStore.listenAutoScroll
                  ? "hand.draw.fill"
                  : "hand.draw")
            .actionLabelStyle(iconSize: frameSize18 * 1.25, frameSize: max(32, frameSize26))
        }
    }

    private var voiceMenu: some View {
        @Bindable var prefStore = preferencesStore
        let title: LocalizedStringKey = "Voice"
        return Menu {
            Section(title) {
                ForEach(ListenVoice.allCases) { voice in
                    Toggle(isOn: selectionBinding($prefStore.listenVoice, equals: voice)) {
                        Text(verbatim: voice.rawValue)
                    }
                }
            }
        } label: {
            Label(title, systemImage: "person.wave.2")
                .actionLabelStyle(iconSize: frameSize18 * 1.25, frameSize: max(32, frameSize26))
        }
    }

    /// Menus can't host a Slider, so the rate control lives in a popover
    private var rateButton: some View {
        @Bindable var prefStore = preferencesStore
        let title: LocalizedStringKey = "Speaking Rate"
        return Button {
            isRatePopoverPresented = true
        } label: {
            Label(title,
                  systemImage: (prefStore.listenRate * 10).rounded() / 10 != 1 // round to .1
                  ? "gauge.with.needle.fill"
                  : "gauge.with.needle")
            .actionLabelStyle(iconSize: frameSize18 * 1.25, frameSize: max(32, frameSize26))
        }
        .popover(isPresented: $isRatePopoverPresented) {
            let percent = prefStore.listenRate.formatted(.percent.precision(.fractionLength(0)))

            VStack(spacing: 12) {
                // Speaking Rate
                Text(title)
                    .font(.headline)

                // Slider
                Slider(value: $prefStore.listenRate,
                       in: ListenAudioOutput.rateRange,
                       step: 0.1) {
                    Text(title)
                } minimumValueLabel: {
                    Image(systemName: "tortoise")
                } maximumValueLabel: {
                    Image(systemName: "hare")
                }
                .accessibilityValue(percent)

                // Value
                Text(percent)
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            .padding()
            .frame(width: 260)
            .tint(.primary)
            .presentationCompactAdaptation(.popover)
        }
    }

    /// Bool binding that is on when `source == value`; turning it on selects `value`
    private func selectionBinding<T: Equatable>(_ source: Binding<T>, equals value: T) -> Binding<Bool> {
        Binding(get: { source.wrappedValue == value },
                set: { isOn in if isOn { source.wrappedValue = value } })
    }

    // MARK: Views (Skip Buttons)

    private var prevButton: some View {
        Button {
            Task {
                await readerStore.selectAdjacentChapter(.previous)
            }
            triggerHaptic.toggle()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: chevronSymbolSize,
                              weight: .bold))
                .foregroundStyle(.foreground)
            // 60 pt minimum tap area
                .frame(minWidth: 60, minHeight: 60, alignment: .center)
                .contentShape(Rectangle())
        }
        // Button
        .buttonStyle(.automatic)
        .glassEffect(.clear.interactive(), in: .circle)
        .frame(width: 60, height: 60)
        // Accessibility
        .accessibilityLabel("Previous Chapter")
        .accessibilityShowsLargeContentViewer()
        .disabled(readerStore.isPrevNavigationDisabled)
        .opacity(readerStore.isPrevNavigationDisabled ? 0.35 : 1)
    }

    private var nextButton: some View {
        Button {
            Task {
                await readerStore.selectAdjacentChapter(.next)
            }
            triggerHaptic.toggle()
        } label: {
            Image(systemName: "chevron.right")
                .font(.system(size: chevronSymbolSize,
                              weight: .bold))
                .foregroundStyle(.foreground)
            // 60 pt minimum tap area
                .frame(minWidth: 60, minHeight: 60, alignment: .center)
                .contentShape(Rectangle())
        }
        // Button
        .buttonStyle(.automatic)
        .glassEffect(.clear.interactive(), in: .circle)
        .frame(width: 60, height: 60)
        // Accessibility
        .accessibilityLabel("Next Chapter")
        .accessibilityShowsLargeContentViewer()
        .disabled(readerStore.isNextNavigationDisabled)
        .opacity(readerStore.isNextNavigationDisabled ? 0.35 : 1)
    }

    // MARK: Views (Center Button)

    /// Single stable Button so the interactive glass effect survives state changes.
    /// Swapping distinct Buttons per state destroys the glass mid-press animation.
    private var centerButton: some View {
        Button {
            centerAction()
            triggerHaptic.toggle()
        } label: {
            centerLabel
                .listenSheetBigButtonLabelStyle()
        }
        .disabled(isCenterDisabled)
        .listenSheetProgressRingOverlay(centerProgress)
        .buttonStyle(.automatic)
        .glassEffect(.clear.interactive(), in: .circle)
        .frame(width: 80, height: 80)
    }

    @ViewBuilder private var centerLabel: some View {
        switch listenStore.state {
        case .downloading, .preparing:
            ProgressView()
                .controlSize(.large)
        default:
            // One Label with a changing symbol so .replace can morph play <-> pause
            Label(centerTitle, systemImage: centerSymbol)
                .contentTransition(.symbolEffect(.replace))
        }
    }

    private var centerTitle: LocalizedStringKey {
        switch listenStore.state {
        case .playing: "Pause"
        case .failed: "Error"
        default: "Play"
        }
    }

    private var centerSymbol: String {
        switch listenStore.state {
        case .playing: "pause.fill"
        case .failed: "exclamationmark.triangle.fill"
        default: "play.fill"
        }
    }

    private var isCenterDisabled: Bool {
        switch listenStore.state {
        case .downloading, .preparing:
            true
        case .idle, .needsConstrainedDownloadConfirmation, .finished:
            readerStore.selectedRenderedPassage == nil || readerStore.selectedPassageKey == nil
        case .playing, .paused, .failed:
            false
        }
    }

    private var centerProgress: Double? {
        switch listenStore.state {
        case .downloading(let progress): progress
        case .playing, .paused: listenStore.progress
        default: nil
        }
    }

    /// Current failure, if any (drives alert message)
    private var currentFailure: ListenStore.ListenFailure? {
        if case .failed(let failure) = listenStore.state { failure } else { nil }
    }

    private func centerAction() {
        switch listenStore.state {
        case .playing: listenStore.pause()
        case .paused: listenStore.resume()
        case .idle, .needsConstrainedDownloadConfirmation, .finished, .failed: startPlayback()
        case .downloading, .preparing: break
        }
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

/// Common modifier group
private struct ListenSheetProgressRingModifier: ViewModifier {
    let progress: Double?
    func body(content: Content) -> some View {
        content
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
}

private extension View {
    /// Shared icon-only style for the action row (32pt minimum circular touch target)
    func actionLabelStyle(iconSize: CGFloat, frameSize: CGFloat) -> some View {
        self
            .labelStyle(.iconOnly)
            .font(.system(size: iconSize))
            .foregroundStyle(.primary)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: frameSize, height: frameSize)
            .contentShape(.circle)
    }

    func listenSheetBigButtonLabelStyle() -> some View {
        modifier(ListenSheetBigButtonModifier())
    }

    func listenSheetProgressRingOverlay(_ progress: Double?) -> some View {
        modifier(ListenSheetProgressRingModifier(progress: progress))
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
