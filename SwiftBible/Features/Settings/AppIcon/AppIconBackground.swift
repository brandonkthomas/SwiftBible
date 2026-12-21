//
//  AppIconBackground.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-20.
//

import SwiftUI

/// All available app icon background color customizations
enum AppIconBackground: String, CaseIterable {
    case parchment // original
    case clay
    case wheat
    case olive
    case sky
    case heather
    case blush
    case ash
}

extension AppIconBackground {
    /// Computed display name
    var displayName: LocalizedStringResource {
        switch self {
        case .parchment:
            return .init(stringLiteral: "Parchment")
        case .clay:
            return .init(stringLiteral: "Clay")
        case .wheat:
            return .init(stringLiteral: "Wheat")
        case .olive:
            return .init(stringLiteral: "Olive")
        case .sky:
            return .init(stringLiteral: "Sky")
        case .heather:
            return .init(stringLiteral: "Heather")
        case .blush:
            return .init(stringLiteral: "Blush")
        case .ash:
            return .init(stringLiteral: "Ash")
        }
    }

    /// Computed background color
    var color: Color {
        switch self {
        case .parchment:
            return .appIconBackgroundParchment
        case .clay:
            return .appIconBackgroundClay
        case .wheat:
            return .appIconBackgroundWheat
        case .olive:
            return .appIconBackgroundOlive
        case .sky:
            return .appIconBackgroundSky
        case .heather:
            return .appIconBackgroundHeather
        case .blush:
            return .appIconBackgroundBlush
        case .ash:
            return .appIconBackgroundAsh
        }
    }
}
