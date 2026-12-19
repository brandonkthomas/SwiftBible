//
//  ListenPanelView.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-16.
//

import SwiftPlatter
import SwiftUI

/// Listen Mode's controls: the platter's expanded row while Listen is open
///
/// The platter removes this view while collapsed or while verses are selected, so nothing that
/// must keep running during playback belongs here; see ListenModeModifier
struct ListenPanelView: View {

    // MARK: Properties (Private, Environment)

    /// Read appEnvironment.readerStore environment value from current view environment
    @Environment(ReaderStore.self) private var readerStore: ReaderStore

    /// Read appEnvironment.preferencesStore environment value from current view environment
    @Environment(PreferencesStore.self) private var preferencesStore: PreferencesStore

    /// What's our current configured theme?
    @Environment(\.readerTheme) private var readerTheme

    // MARK: Properties (Private)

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
        VStack(spacing: 18) {
            // Passage Title / State texts
            VStack(spacing: 6) {
                ListenPassageTitleView()
                    .font(readerTheme.font(fixedSize: labelFontSize, weight: .medium))

                ListenTimeLeftView()
                    .font(readerTheme.font(fixedSize: labelFontSize2, weight: .regular))
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 12)

            // Prev/PlayPause/Next buttons
            HStack(spacing: 24) {
                // Prev chapter button
                prevButton

                // Center Play/Pause button
                ListenPlayButton(diameter: 80, symbolSize: 32, showsProgress: true)
                    .glassEffect(.clear.interactive(), in: .circle)

                // Next chapter button
                nextButton
            }
            // trigger slight haptic feedback on tap
            .sensoryFeedback(.selection, trigger: triggerHaptic)

            // Actions
            HStack(spacing: 32) {
                autoAdvanceMenu
                autoScrollMenu
                voiceMenu
                rateButton
            }
        }
        .frame(maxWidth: .infinity)
        // Monochrome accent (menu labels, checkmarks, progress ring)
        .tint(.primary)
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 10)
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
            .actionLabelStyle(iconSize: frameSize18 * 1.25,
                              frameSize: max(32, frameSize26))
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
                  ? "arrow.up.and.down.circle.fill"
                  : "arrow.up.and.down.circle")
            .actionLabelStyle(iconSize: frameSize18 * 1.25,
                              frameSize: max(32, frameSize26))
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
                .actionLabelStyle(iconSize: frameSize18 * 1.25,
                                  frameSize: max(32, frameSize26))
        }
    }

    /// Menus can't host a Slider, so the rate control lives in a popover
    private var rateButton: some View {
        @Bindable var prefStore = preferencesStore
        let title: LocalizedStringKey = "Speaking Rate"
        return Button {
            isRatePopoverPresented = true
        } label: {
            let rate = (prefStore.listenRate * 10).rounded() / 10
            Label(title,
                  systemImage: rate <= 0.60 // round to .1
                  ? "gauge.with.dots.needle.0percent"
                  : rate <= 0.99
                    ? "gauge.with.dots.needle.33percent"
                    : rate == 1
                        ? "gauge.with.dots.needle.50percent"
                        : rate >= 1.8
                            ? "gauge.with.dots.needle.100percent"
                            : "gauge.with.dots.needle.67percent")
            .actionLabelStyle(iconSize: frameSize18 * 1.25,
                              frameSize: max(32, frameSize26))
        }
        .popover(isPresented: $isRatePopoverPresented, arrowEdge: .bottom) {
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
        // dims the symbol while disabled; opacity on a glass button flickers as the platter resizes
        .buttonStyle(.platter)
        .glassEffect(.clear.interactive(), in: .circle)
        .frame(width: 60, height: 60)
        // Accessibility
        .accessibilityLabel("Previous Chapter")
        .accessibilityShowsLargeContentViewer()
        .disabled(readerStore.isPrevNavigationDisabled)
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
        // dims the symbol while disabled; opacity on a glass button flickers as the platter resizes
        .buttonStyle(.platter)
        .glassEffect(.clear.interactive(), in: .circle)
        .frame(width: 60, height: 60)
        // Accessibility
        .accessibilityLabel("Next Chapter")
        .accessibilityShowsLargeContentViewer()
        .disabled(readerStore.isNextNavigationDisabled)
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
}

// MARK: Previews

#Preview {
    ListenPanelView()
        .padding()
        .previewEnvironment()
}
