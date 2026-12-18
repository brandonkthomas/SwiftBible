//
//  TabScreensView.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-18.
//

import SwiftPlatter
import SwiftUI

/// All 4 tab views -- platter in ContentView switches between them
///
/// - ZStack rather than TabView: TabView takes a hidden tab offscreen + reloading Reader was slow.
///   Here an opened tab stays in place and only its opacity changes, so it fades in w/ platter and keeps state
/// - Separate from ContentView so verse tap / opened sheet (ContentView state) doesnt rebuild every tab
struct TabScreensView: View {

    // MARK: Properties

    @Binding var selectedTab: AppTab

    /// Set by scrolling the Reader
    @Binding var isPlatterCollapsed: Bool

    // MARK: Properties (Private)

    /// Tabs opened so far; a tab's content isn't created until its first visit
    @State private var openedTabs: Set<AppTab> = []

    // MARK: Views

    var body: some View {
        ZStack {
            ForEach(AppTab.allCases, id: \.self) { tab in
                let isSelected = tab == selectedTab

                if isSelected || openedTabs.contains(tab) {
                    screen(for: tab)
                        .opacity(isSelected ? 1 : 0)
                        .allowsHitTesting(isSelected)
                        .accessibilityHidden(!isSelected)
                }
            }
        }
        .animation(.snappy(duration: 0.15), value: selectedTab)
        .onChange(of: selectedTab, initial: true) {
            openedTabs.insert(selectedTab)
        }
    }

    @ViewBuilder
    private func screen(for tab: AppTab) -> some View {
        switch tab {
        case .read:
            ReaderView()
                .platterCollapsesOnScroll($isPlatterCollapsed)
        case .saved:
            LibraryView(onShowInReader: { selectedTab = .read })
        case .settings:
            SettingsView()
                .font(.body)
        case .search:
            SearchView(onShowInReader: { selectedTab = .read })
                .font(.body)
        }
    }
}
