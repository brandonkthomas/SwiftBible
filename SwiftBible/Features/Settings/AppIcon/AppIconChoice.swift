//
//  AppIconChoice.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-20.
//

/// Customization of the app icon (background color and Bible color)
struct AppIconChoice: Equatable {
    var background: AppIconBackground
    var bible: AppIconBible

    var alternateIconName: String? {
        if self.background == .parchment && self.bible == .brown {
            return nil // "AppIcon"
        } else {
            let bgString = self.background.rawValue.capitalizingFirstLetter()
            let bibleString = self.bible.rawValue.capitalizingFirstLetter()
            return "AppIcon-\(bgString)-\(bibleString)"
        }
    }
}

extension AppIconChoice {
    /// Build AppIconChoice instance from a string
    init(alternateIconName: String?) {
        let allChoices = AppIconBackground.allCases.flatMap { background in
            AppIconBible.allCases.map { AppIconChoice(background: background, bible: $0) }
        }

        self = allChoices.first { $0.alternateIconName == alternateIconName }
        ?? AppIconChoice(background: .parchment, bible: .brown)
    }

    /// Whether this choice differs from another icon iOS currently shows (nil means the main icon)
    func isDifferent(from currentIconName: String?) -> Bool {
        self.alternateIconName != currentIconName
    }
}
