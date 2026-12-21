//
//  AppIconChoiceTests.swift
//  SwiftBibleTests
//

import Foundation
import SwiftUI
import Testing
@testable import SwiftBible

/// AppIconChoice turns a background + Bible color into the icon name iOS expects
@MainActor
struct AppIconChoiceTests {

    /// Parchment + brown is the app's main icon, and iOS switches back to that one with nil
    @Test func mainIconHasNoAlternateName() {
        let choice = AppIconChoice(background: .parchment, bible: .brown)

        #expect(choice.alternateIconName == nil)
    }

    /// Changing either color away from the main icon gives a name; background comes first
    @Test func otherChoicesAreNamedBackgroundThenBible() {
        #expect(AppIconChoice(background: .wheat, bible: .navy).alternateIconName == "AppIcon-Wheat-Navy")
        #expect(AppIconChoice(background: .parchment, bible: .black).alternateIconName == "AppIcon-Parchment-Black")
        #expect(AppIconChoice(background: .clay, bible: .brown).alternateIconName == "AppIcon-Clay-Brown")
    }

    /// Every combination matches one of the 23 icons built into the app, and none is left over;
    /// a misspelled name would only fail once someone picked that icon
    @Test func namesMatchTheIconsInTheApp() throws {
        let icons = try #require(Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any])
        let alternateIcons = try #require(icons["CFBundleAlternateIcons"] as? [String: Any])

        var names: Set<String> = []
        for background in AppIconBackground.allCases {
            for bible in AppIconBible.allCases {
                if let name = AppIconChoice(background: background, bible: bible).alternateIconName {
                    names.insert(name)
                }
            }
        }

        #expect(names == Set(alternateIcons.keys))
    }

    // MARK: - Step 2: choice from the current icon name

    /// iOS reports nil while the main icon is showing
    @Test func nilNameIsTheMainIcon() {
        let choice = AppIconChoice(alternateIconName: nil)

        #expect(choice == AppIconChoice(background: .parchment, bible: .brown))
    }

    /// Reading back any name gives the same colors that made it
    @Test func everyChoiceSurvivesARoundTrip() {
        for background in AppIconBackground.allCases {
            for bible in AppIconBible.allCases {
                let choice = AppIconChoice(background: background, bible: bible)

                #expect(AppIconChoice(alternateIconName: choice.alternateIconName) == choice)
            }
        }
    }

    /// A name the app no longer has (like one from before the rename) falls back to the main icon
    @Test func unknownNameIsTheMainIcon() {
        let main = AppIconChoice(background: .parchment, bible: .brown)

        #expect(AppIconChoice(alternateIconName: "AppIcon-Butter-Navy") == main)
        #expect(AppIconChoice(alternateIconName: "AppIcon-Wheat") == main)
        #expect(AppIconChoice(alternateIconName: "") == main)
    }

    // MARK: - Step 3: change only when different

    /// A choice other than the icon showing now needs a change
    @Test func newChoiceIsDifferent() {
        #expect(AppIconChoice(background: .wheat, bible: .navy).isDifferent(from: nil))
    }

    /// The icon already showing needs no change, so iOS shows no alert
    @Test func currentIconIsNotDifferent() {
        #expect(!AppIconChoice(background: .clay, bible: .brown).isDifferent(from: "AppIcon-Clay-Brown"))
        #expect(!AppIconChoice(background: .parchment, bible: .brown).isDifferent(from: nil))
    }

    /// Going back to the main icon from an alternate one is a change
    @Test func mainIconIsDifferentFromAnAlternate() {
        #expect(AppIconChoice(background: .parchment, bible: .brown).isDifferent(from: "AppIcon-Clay-Brown"))
    }

    // MARK: - Step 4: names and colors for the picker

    /// Backgrounds show these names, in swatch order
    @Test func backgroundDisplayNames() {
        let names = AppIconBackground.allCases.map { String(localized: $0.displayName) }

        #expect(names == ["Parchment", "Clay", "Wheat", "Olive", "Sky", "Heather", "Blush", "Ash"])
    }

    /// Bibles show these names, in swatch order
    @Test func bibleDisplayNames() {
        let names = AppIconBible.allCases.map { String(localized: $0.displayName) }

        #expect(names == ["Brown", "Black", "Navy"])
    }

    /// Each background uses its own color set, so a copy-paste slip (clay showing sky) fails here
    @Test func backgroundColorsMatchTheirColorSets() {
        let environment = EnvironmentValues()

        for background in AppIconBackground.allCases {
            let colorSet = Color("AppIconBackground\(background.rawValue.capitalized)")

            #expect(background.color.resolve(in: environment) == colorSet.resolve(in: environment),
                    "\(background)")
        }
    }
}
