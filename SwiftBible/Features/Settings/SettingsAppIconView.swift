//
//  SettingsAppIconView.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-20.
//

import OSLog
import SwiftUI

struct SettingsAppIconView: View {

    // MARK: Properties (Private, Env/Namespace)

    /// Used for change appearance / apply buttons' liquid glass container
    @Namespace private var glassNamespace

    /// Current system colorscheme
    @Environment(\.colorScheme) private var systemColorScheme

    // MARK: Properties (Private, UI)

    @State private var tentativeChoice: AppIconChoice = .init(alternateIconName: UIApplication.shared.alternateIconName)

    @State private var activeChoiceString: String? = UIApplication.shared.alternateIconName

    /// Did changing icon fail?
    @State private var didChangeFail: Bool = false
    @State private var didChangeFailWithBusyStatus: Bool = false

    /// User-toggled appearance for AppIconPreview; nil = follow system
    @State private var colorSchemeOverride: ColorScheme?

    /// Effective appearance for AppIconPreview
    private var colorScheme: ColorScheme {
        colorSchemeOverride ?? systemColorScheme
    }

    /// Have we made any changes?
    private var currentChoiceIsIdentical: Bool {
        !self.tentativeChoice.isDifferent(from: activeChoiceString)
    }

    private static let logger = Logger(subsystem: "SwiftBible", category: "SettingsAppIconView")

    // MARK: Views

    var body: some View {
        VStack(spacing: 24) {
            // Preview
            AppIconPreview(choice: tentativeChoice,
                           appearance: colorScheme)
            .shadow(color: .black.opacity(0.15), radius: 10, x: 0, y: 3)

            GlassEffectContainer(spacing: 10) {
                HStack {
                    // Change Preview Appearance
                    Button {
                        withAnimation(.easeInOut(duration: 0.4)) {
                            colorSchemeOverride = colorScheme == .light ? .dark : .light
                        }
                    } label: {
                        Label(colorScheme == .light ? "Preview Dark Icon" : "Preview Light Icon",
                              systemImage: colorScheme == .light ? "moon.fill" : "sun.max.fill")
                        .contentTransition(.symbolEffect(.replace))
                        .padding(10)
                    }
                    .buttonStyle(.glass)
                    .glassEffectID("appearance", in: glassNamespace)

                    // Apply Changes
                    Button {
                        Task {
                            do {
                                try await self.applyChoice()
                            } catch let error as POSIXError where error.code == .EAGAIN {
                                Self.logger.error("Failed to apply choice: \(error)")
                                didChangeFailWithBusyStatus = true
                            } catch {
                                Self.logger.error("Failed to apply choice: \(error)")
                                didChangeFail = true
                            }
                        }
                    } label: {
                        Label("Apply",
                              systemImage: "checkmark")
                        .padding(10)
                    }
                    .buttonStyle(.glassProminent)
                    .glassEffectID("apply", in: glassNamespace)
                    .disabled(currentChoiceIsIdentical)
                }
            }

            // Background picker
            VStack(spacing: 12) {
                SwatchRow(items: AppIconBackground.allCases,
                          selection: $tentativeChoice.background,
                          color: \.color)
                VStack {
                    Text("Background Color")
                        .font(.headline)
                    Text(tentativeChoice.background.displayName)
                }
            }

            // Bible picker
            VStack(spacing: 12) {
                SwatchRow(items: AppIconBible.allCases,
                          selection: $tentativeChoice.bible,
                          color: \.color)
                VStack {
                    Text("Bible Color")
                        .font(.headline)
                    Text(tentativeChoice.bible.displayName)
                }
            }
        }
        .navigationTitle("App Icon")
        .navigationBarTitleDisplayMode(.inline)
        // Change failure popup
        .alert("Unable to Change Icon",
               isPresented: $didChangeFail) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Please try again.")
        }
        .alert("Unable to Change Icon",
               isPresented: $didChangeFailWithBusyStatus) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Your iPhone rejected the icon change request. Please restart your device and try again.")
        }
    }

    // MARK: Functions

    private func applyChoice() async throws {
        guard !currentChoiceIsIdentical else {
            return
        }
        activeChoiceString = self.tentativeChoice.alternateIconName
        try await UIApplication.shared.setAlternateIconName(self.tentativeChoice.alternateIconName)
    }
}

#Preview {
    NavigationStack {
        SettingsAppIconView()
    }
    .previewEnvironment()
}
