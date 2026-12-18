//
//  PlatterTopRow.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-17.
//

import Foundation
import SwiftPlatter

/// Definitions for top row area of Platter
enum PlatterTopRow: PlatterRow {
    case passagePicker, verseActions, listen, search

    /// Which row to show in various scenarios
    static func row(for tab: AppTab,
                    loadState: ReaderLoadState,
                    hasSelection: Bool,
                    isListenActive: Bool) -> PlatterTopRow? {
        switch tab {
        case .read:
            switch loadState {
            case .loaded:
                return isListenActive
                ? hasSelection ? .verseActions : .listen
                : hasSelection ? .verseActions : .passagePicker
            case .loading:
                return isListenActive ? .listen : nil
            case .failed("No connection"),
                 .emptyTranslations,
                 .emptyBooks,
                 .emptyChapters,
                 .offline:
                return .passagePicker // just being explicit
            default:
                return .passagePicker
            }
        case .search:
            return .search
        case .saved,
             .settings:
            return nil
        }
    }

    /// Which style do we use for this row?
    var platterRowStyle: PlatterRowStyle {
        switch self {
        case .passagePicker,
             .verseActions:
            .capsule()
        case .listen:
            .panel
        case .search:
            .bare()
        }
    }
}
