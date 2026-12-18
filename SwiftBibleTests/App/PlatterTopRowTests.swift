//
//  PlatterTopRowTests.swift
//  SwiftBibleTests
//

import Testing
@testable import SwiftBible

/// Navbar step 2a: which row sits above the tab bar, if any
@MainActor
struct PlatterTopRowTests {

    /// Read shows the passage picker, or the verse actions while verses are selected
    @Test func readRowFollowsSelection() {
        #expect(PlatterTopRow.row(for: .read, loadState: .loaded,
                                  hasSelection: false, isListenActive: false) == .passagePicker)
        #expect(PlatterTopRow.row(for: .read, loadState: .loaded,
                                  hasSelection: true, isListenActive: false) == .verseActions)
    }

    /// Only loading hides the passage picker: it's how the reader gets out of every other state
    @Test(arguments: [ReaderLoadState.idle, .loaded, .offline,
                      .emptyTranslations, .emptyBooks, .emptyChapters,
                      .failed("No connection"), .failed("Any other message")])
    func onlyLoadingHidesThePicker(loadState: ReaderLoadState) {
        #expect(PlatterTopRow.row(for: .read, loadState: loadState,
                                  hasSelection: false, isListenActive: false) == .passagePicker)
    }

    /// Listen Mode replaces the picker and survives a reload; selecting verses covers it
    @Test func listenReplacesThePicker() {
        #expect(PlatterTopRow.row(for: .read, loadState: .loading,
                                  hasSelection: false, isListenActive: false) == nil)
        #expect(PlatterTopRow.row(for: .read, loadState: .loading,
                                  hasSelection: false, isListenActive: true) == .listen)
        #expect(PlatterTopRow.row(for: .read, loadState: .loaded,
                                  hasSelection: true, isListenActive: true) == .verseActions)
    }

    /// Only Read cares about selection, loading and Listen Mode
    @Test func otherTabsIgnoreReaderState() {
        #expect(PlatterTopRow.row(for: .search, loadState: .loading,
                                  hasSelection: true, isListenActive: true) == .search)
        #expect(PlatterTopRow.row(for: .saved, loadState: .loaded,
                                  hasSelection: true, isListenActive: true) == nil)
        #expect(PlatterTopRow.row(for: .settings, loadState: .loaded,
                                  hasSelection: true, isListenActive: true) == nil)
    }
}
