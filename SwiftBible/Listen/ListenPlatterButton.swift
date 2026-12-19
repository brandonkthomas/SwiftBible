//
//  ListenPlatterButton.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-18.
//

import SwiftPlatter
import SwiftUI

/// Opens and closes Listen Mode from the platter;
///
/// - icon is tinted while Listen Mode is open, pulses while audio is playing
/// - Own view so ListenStore's frequent state changes don't rebuild ContentView
struct ListenPlatterButton: View {

    // MARK: Properties

    /// Listen Mode is open; tints the icon
    let isActive: Bool

    let action: () -> Void

    // MARK: Properties (Private, Environment)

    /// Read appEnvironment.listenStore environment value from current view environment
    @Environment(ListenStore.self) private var listenStore: ListenStore

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    // MARK: Views

    var body: some View {
        let isPlaying = listenStore.state == .playing

        PlatterCircleButton(String(localized: "Listen"),
                            systemImage: "waveform",
                            isSelected: isActive,
                            action: action)
            .symbolEffect(.variableColor.iterative,
                          options: .repeating,
                          isActive: isPlaying && !systemReduceMotion)
    }
}
