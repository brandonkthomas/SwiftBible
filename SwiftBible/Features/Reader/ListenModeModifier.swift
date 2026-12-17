//
//  ListenModeModifier.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-11-17.
//

import OSLog
import SwiftUI

struct ListenModeModifier: ViewModifier {

    // MARK: Properties

    /// Mirrors tab bar minimization; provided by the owner of `tabViewBottomAccessory`,
    /// since `tabViewBottomAccessoryPlacement` is only set inside the accessory's content
    let isTabBarExpanded: Bool

    // MARK: Properties (Private)

    /// Is the Listen Mode sheet showing?
    @State private var isListenModeSheetPresented = false

    // MARK: Properties (Private, Environment)

    /// Read appEnvironment.readerStore environment value from current view environment
    @Environment(ReaderStore.self) private var readerStore: ReaderStore

    /// Read appEnvironment.listenStore environment value from current view environment
    @Environment(ListenStore.self) private var listenStore: ListenStore

    /// Read appEnvironment.preferencesStore environment value from current view environment
    @Environment(PreferencesStore.self) private var preferencesStore: PreferencesStore

    // MARK: Properties (Private, Constants)

    private static let logger = Logger(subsystem: "SwiftBible", category: "ListenModeModifier")

    // MARK: Functions (Implementations)

    /// Apply left/right overlays to the parent view
    func body(content: Content) -> some View {
        // Listen Mode
        // - Auto-scroll and realtime word/line highlight
        // - Show small sheet w/ play/pause, pacing, auto-advance chapter, voice
        content
            .safeAreaInset(edge: .bottom, alignment: .trailing, spacing: nil) {
                if readerStore.loadState == .loaded && preferencesStore.showListenMode {
                    Button {
                        isListenModeSheetPresented = true
                    } label: {
                        Image(systemName: "waveform")
                            .frame(width: 24, height: 24)
                            .imageScale(.large)
                            .foregroundStyle(Color.primary)
                            .padding(10)
                    }
                    .glassEffect(.regular.interactive(), in: .circle)
                    .safeAreaPadding(.trailing, 20)
                    .safeAreaPadding(.bottom, 8)
                    .opacity(isTabBarExpanded ? 1 : 0)
                    .allowsHitTesting(isTabBarExpanded)
                    .accessibilityHidden(!isTabBarExpanded)
                    .animation(
                        isTabBarExpanded
                        ? .bouncy(duration: 0.3)
                        : .bouncy(duration: 0.4), // slightly longer on collapse
                        value: isTabBarExpanded
                    )
                }
            }
            .sheet(
                isPresented: $isListenModeSheetPresented,
                onDismiss: {
                    listenStore.stop()
                },
                content: {
                    ListenSheetView()
                }
            )
    }
}

extension View {
    func listenModeButton(isTabBarExpanded: Bool) -> some View {
        modifier(ListenModeModifier(isTabBarExpanded: isTabBarExpanded))
    }
}
