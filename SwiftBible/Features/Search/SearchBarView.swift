//
//  SearchBarView.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-11-21.
//

import SwiftUI

/// Search field and filters; the platter's row above its tabs on the Search tab
struct SearchBarView: View {

    // MARK: Properties

    /// Is the text field focused? Owned by ContentView, which hides the tab bar while typing
    var isFocused: FocusState<Bool>.Binding

    // MARK: Properties (Proj Env, Private)

    /// Read appEnvironment.searchStore environment value from current view environment
    @Environment(SearchStore.self) private var searchStore: SearchStore

    /// Read appEnvironment.readerStore environment value from current view environment
    @Environment(ReaderStore.self) private var readerStore: ReaderStore

    /// Read appEnvironment.catalogStore environment value from current view environment
    @Environment(BibleCatalogStore.self) private var bibleCatalogStore: BibleCatalogStore

    // MARK: Properties (Private)

    /// Height of the field and its buttons; matches the platter's row height
    private static let height: CGFloat = 50

    /// Used for filter/close buttons' liquid glass container
    @Namespace private var glassNamespace

    /// Translation shown in the filter menu; picking one may search again
    private var selectedTranslationID: Binding<Translation.ID?> {
        Binding(
            get: { searchStore.effectiveTranslationID(readerTranslationID: readerStore.selectedTranslation?.id) },
            set: { translationID in
                Task { await searchStore.selectTranslation(translationID) }
            }
        )
    }

    // MARK: Views

    /// Main body
    var body: some View {
        HStack(spacing: 8) {
            searchField
            filterAndCloseButtons
        }
        .tint(.primary)
        .animation(.smooth, value: isFocused.wrappedValue)
    }

    ///
    private var searchField: some View {
        @Bindable var store = searchStore

        return HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.primary)
                .font(.system(.body, weight: .medium))
            TextField(text: $store.query, label: {
                Text("Search")
                    .foregroundStyle(Color.secondary)
            })
            .focused(isFocused)
            .submitLabel(.search)
            .autocorrectionDisabled()
            .onSubmit {
                submit()
            }

            // Clear the text only; Bible results stay until the next search
            if !searchStore.query.isEmpty {
                Button {
                    searchStore.query = ""
                    isFocused.wrappedValue = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        // 44 pt tap area without pushing the text away
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.trailing, -14)
                .accessibilityLabel("Clear Text")
            }
        }
        .padding(.horizontal, 16)
        .frame(height: Self.height)
        // Padding isn't part of the TextField's hit area, so route taps on the whole capsule to focus
        .contentShape(.capsule)
        .onTapGesture { isFocused.wrappedValue = true }
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    ///
    private var filterAndCloseButtons: some View {
        @Bindable var store = searchStore
        let scope = searchStore.scope
        let translations = bibleCatalogStore.translationsByTitle

        // Container lets the menu and X morph into each other
        return GlassEffectContainer {
            HStack {
                // Filters
                Menu {
                    Section("Filter By") {
                        // Scope
                        Picker(selection: $store.scope) {
                            ForEach(SearchScope.allCases) { scope in
                                Label(scope.title, systemImage: scope.systemImage)
                                    .tag(scope)
                            }
                        } label: {
                            Label("Source", systemImage: "archivebox")
                            Text(scope.title)
                                .foregroundStyle(Color.secondary)
                        }
                        .pickerStyle(.menu)

                        // Translations
                        Picker(selection: selectedTranslationID) {
                            ForEach(translations) { translation in
                                Text(verbatim: translation.title)
                                    .tag(Optional(translation.id))
                            }
                        } label: {
                            Label("Translation", systemImage: "text.book.closed")
                            if let abbreviation = translations.first(where: { $0.id == selectedTranslationID.wrappedValue })?.abbreviation {
                                Text(verbatim: abbreviation)
                                    .foregroundStyle(Color.secondary)
                            }
                        }
                        .pickerStyle(.menu)
                    }
                } label: {
                    Label("Filters", systemImage: "line.3.horizontal.decrease")
                        .labelStyle(.iconOnly)
                        .imageScale(.large)
                        .frame(width: Self.height, height: Self.height)
                        .contentShape(.circle)
                        .foregroundStyle(scope == .all ? Color.primary : Color(.systemBackground))
                        .background(scope == .all ? Color.clear : Color.accent, in: .circle)
                }
                .menuOrder(.fixed)
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("trailing", in: glassNamespace)

                // Close
                if isFocused.wrappedValue {
                    Button {
                        searchStore.query = ""
                        isFocused.wrappedValue = false
                        // ensure SearchStore resets state
                        submit()
                    } label: {
                        Label("Reset Search", systemImage: "xmark")
                            .labelStyle(.iconOnly)
                            .imageScale(.large)
                            .frame(width: Self.height, height: Self.height)
                            .contentShape(.circle)
                    }
                    .glassEffect(.regular.interactive(), in: .circle)
                    .glassEffectID("trailing", in: glassNamespace)
                }
            }
        }
    }

    // MARK: Functions (Private)

    /// Search for what's in the field; blank resets the Search tab
    private func submit() {
        Task {
            await searchStore.search(for: searchStore.query,
                                     readerTranslationID: readerStore.selectedTranslation?.id)
        }
    }
}

#Preview {
    @Previewable @FocusState var isFocused: Bool

    SearchBarView(isFocused: $isFocused)
        .padding()
        .previewEnvironment()
}
