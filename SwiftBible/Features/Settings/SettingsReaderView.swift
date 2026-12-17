//
//  SettingsReaderView.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-11-16.
//

import SwiftUI

struct SettingsReaderView: View {

    // MARK: Properties (Private)

    /// Read appEnvironment.preferencesStore environment value from current view environment
    @Environment(PreferencesStore.self) private var preferencesStore: PreferencesStore

    /// Main body
    var body: some View {
        @Bindable var prefStore = preferencesStore
        List {
            // Listen Mode
            Section {
                Toggle(isOn: $prefStore.showListenMode,
                       label: {
                    Text("Show Listen Mode")
                })
            } header: {
                Text("Listen Mode")
            } footer: {
                Text("When enabled, tap the waveform icon while reading to listen to the Bible spoken aloud.")
                    .font(.footnote)
            }

            // Auto-Lock
            Section {
                Toggle(isOn: $prefStore.disableReaderAutoLock,
                       label: {
                    Text("Prevent Auto-Lock")
                })
            } footer: {
                let message = prefStore.disableReaderAutoLock
                ? "Your device will remain awake while reading."
                : "Your device will respect its configured Auto-Lock setting."
                Text(message)
                    .font(.footnote)
            }
        }
        .navigationTitle("Read")
    }
}

#Preview {
    NavigationStack {
        SettingsReaderView()
    }
    .previewEnvironment(PreviewEnvironment(repository: FakeBibleRepository(throwWhenLoadingTranslations: true)))
}
