//
//  AppTabTests.swift
//  SwiftBibleTests
//

import Testing
@testable import SwiftBible

/// Navbar step 1: AppTab names every tab once, for ContentView and the new bottom platter
@MainActor
struct AppTabTests {

    /// Search gets its own circle button beside the bar, so it isn't one of the bar's tabs
    @Test func barTabsLeaveOutSearch() {
        #expect(AppTab.barTabs == [.read, .saved, .settings])
    }

    /// Titles are what VoiceOver reads; the platter's bar shows icons only
    @Test func titlesMatchTheCurrentTabs() {
        #expect(AppTab.allCases.map(\.title) == ["Read", "Saved", "Settings", "Search"])
    }

    /// The platter draws a symbol exactly as named, so the filled versions are spelled out
    @Test func symbolsUseFilledVersions() {
        #expect(AppTab.allCases.map(\.systemImage) == ["book.fill",
                                                       "bookmark.fill",
                                                       "switch.2",
                                                       "magnifyingglass"])
    }
}
