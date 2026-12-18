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
/// - icon pulses and changes color while audio is playing
/// - Own view so ListenStore's frequent state changes don't rebuild ContentView
struct ListenPlatterButton: View {

    // MARK: Properties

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
                            isSelected: isPlaying,
                            action: action)
            .symbolEffect(.variableColor.iterative,
                          options: .repeating,
                          isActive: isPlaying && !systemReduceMotion)
    }
}
