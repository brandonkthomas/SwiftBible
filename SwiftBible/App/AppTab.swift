//
//  AppTab.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-17.
//

import Foundation

/// Collection of available tabs for SwiftBible
enum AppTab: CaseIterable {
    case read, saved, settings, search

    /// Which tabs exist only on the tab BAR?
    static let barTabs: [AppTab] = [.read, .saved, .settings]

    var title: String {
        switch self {
        case .read: String(localized: "Read")
        case .saved: String(localized: "Saved")
        case .settings: String(localized: "Settings")
        case .search: String(localized: "Search")
        }
    }

    var systemImage: String {
        switch self {
        case .read: "book.fill"
        case .saved: "bookmark.fill"
        case .settings: "switch.2"
        case .search: "magnifyingglass"
        }
    }
}
