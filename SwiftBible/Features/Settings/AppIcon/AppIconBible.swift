//
//  AppIconBible.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-20.
//

import SwiftUI

/// All available app icon Bible color customizations
enum AppIconBible: String, CaseIterable {
    case brown // original
    case black
    case navy
}

extension AppIconBible {
    /// Computed display name
    var displayName: LocalizedStringResource {
        switch self {
        case .brown:
            return .init(stringLiteral: "Brown")
        case .black:
            return .init(stringLiteral: "Black")
        case .navy:
            return .init(stringLiteral: "Navy")
        }
    }

    /// Computed image resource
    var image: ImageResource {
        switch self {
        case .brown:
            return .appIconBibleBrown
        case .black:
            return .appIconBibleBlack
        case .navy:
            return .appIconBibleNavy
        }
    }

    /// Computed background color
    var color: Color {
        switch self {
        case .brown:
            return .appIconBibleBrownSwatch
        case .black:
            return .appIconBibleBlackSwatch
        case .navy:
            return .appIconBibleNavySwatch
        }
    }
}
