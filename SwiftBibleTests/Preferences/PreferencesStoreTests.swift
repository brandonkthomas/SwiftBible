//
//  PreferencesStoreTests.swift
//  SwiftBibleTests
//
//  Created by Brandon Thomas on 2026-10-23.
//

import Testing
import Foundation
import SwiftUI
@testable import SwiftBible

@MainActor
struct PreferencesStoreTests {

    /// Mirrors PreferencesStore's private key; repeated here so the store's key can stay private
    private static let readerPositionKey = "net.brandonthomas.SwiftBible.readerPosition"
    private static let readerThemeKey = "net.brandonthomas.SwiftBible.readerTheme"
    private static let preferredColorSchemeKey = "net.brandonthomas.SwiftBible.preferredColorScheme"
    private static let readerThemeCustomChangesKey = "net.brandonthomas.SwiftBible.readerThemeCustomChanges"
    private static let readerTextSizeStepKey = "net.brandonthomas.SwiftBible.readerTextSizeStep"
    private static let syncAnnotationsToICloudKey = "net.brandonthomas.SwiftBible.syncAnnotationsToICloud"
    private static let syncAppearanceToICloudKey = "net.brandonthomas.SwiftBible.syncAppearanceToICloud"

    // MARK: Reader Position

    /// A fresh UserDefaults suite with nothing saved reads as nil
    @Test func missingReaderPositionReadsAsNil() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)

        #expect(store.readerPosition == nil)
    }

    /// A second PreferencesStore on the same UserDefaults sees what the first one set,
    /// confirming persistence doesn't depend on any in-memory state of the writer
    @Test func secondStoreOnSameDefaultsReadsFirstStoresPosition() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let position = testPosition()

        let firstStore = PreferencesStore(userDefaults: userDefaults)
        firstStore.readerPosition = position

        let secondStore = PreferencesStore(userDefaults: userDefaults)
        #expect(secondStore.readerPosition == position)
    }

    /// Setting a position and then clearing it leaves nothing for a second store to read
    @Test func clearedReaderPositionReadsAsNil() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let firstStore = PreferencesStore(userDefaults: userDefaults)
        firstStore.readerPosition = testPosition()
        firstStore.readerPosition = nil

        let secondStore = PreferencesStore(userDefaults: userDefaults)
        #expect(secondStore.readerPosition == nil)
    }

    /// Saved data that isn't valid JSON is treated as no position rather than a crash
    @Test func corruptReaderPositionReadsAsNil() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        userDefaults.set(Data("not valid json".utf8), forKey: Self.readerPositionKey)

        let store = PreferencesStore(userDefaults: userDefaults)
        #expect(store.readerPosition == nil)
    }

    // MARK: Reader Theme & Color Scheme

    /// A fresh UserDefaults suite with nothing saved loads the defaults
    @Test func missingThemeAndColorSchemeLoadAsDefaults() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)

        #expect(store.readerTheme == .default)
        #expect(store.preferredColorScheme == .system)
    }

    /// A second PreferencesStore on the same UserDefaults sees the theme and color scheme the first one set
    @Test func secondStoreOnSameDefaultsReadsFirstStoresThemeAndColorScheme() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        // non-default values, so a failed load can't pass by falling back to defaults
        let firstStore = PreferencesStore(userDefaults: userDefaults)
        firstStore.readerTheme = .quiet
        firstStore.preferredColorScheme = .dark

        let secondStore = PreferencesStore(userDefaults: userDefaults)
        #expect(secondStore.readerTheme == .quiet)
        #expect(secondStore.preferredColorScheme == .dark)
    }

    /// Saved strings that don't match any case load as the defaults rather than a crash
    @Test func unknownThemeAndColorSchemeLoadAsDefaults() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        userDefaults.set("not a theme", forKey: Self.readerThemeKey)
        userDefaults.set("not a scheme", forKey: Self.preferredColorSchemeKey)

        let store = PreferencesStore(userDefaults: userDefaults)
        #expect(store.readerTheme == .default)
        #expect(store.preferredColorScheme == .default)
    }

    /// System defers to the device (nil); Light and Dark force their ColorScheme
    @Test(arguments: [
        (PreferredColorScheme.system, ColorScheme?.none),
        (.light, .light),
        (.dark, .dark),
    ])
    func preferredColorSchemeMapsToColorScheme(preferred: PreferredColorScheme, expected: ColorScheme?) {
        #expect(preferred.colorScheme == expected)
    }

    // MARK: Reader Text Size

    /// Nothing saved: no text size step, and the resolved theme has none either
    @Test func missingTextSizeStepLoadsAsZero() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)

        #expect(store.readerTextSizeStep == 0)
        #expect(store.selectedReaderThemeResolved.textSizeStep == 0)
    }

    /// A second PreferencesStore on the same UserDefaults sees the step the first one set
    @Test func secondStoreReadsTextSizeStep() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let firstStore = PreferencesStore(userDefaults: userDefaults)
        firstStore.readerTextSizeStep = 2

        let secondStore = PreferencesStore(userDefaults: userDefaults)
        #expect(secondStore.readerTextSizeStep == 2)
    }

    /// A saved step outside -3...5 (bad data, or a newer build's range) loads clamped
    @Test func outOfRangeTextSizeStepLoadsClamped() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        userDefaults.set(40, forKey: Self.readerTextSizeStepKey)
        #expect(PreferencesStore(userDefaults: userDefaults).readerTextSizeStep == 5)

        userDefaults.set(-40, forKey: Self.readerTextSizeStepKey)
        #expect(PreferencesStore(userDefaults: userDefaults).readerTextSizeStep == -3)
    }

    /// One step for all presets: every resolved theme carries it, not only the selected one
    @Test func resolvedThemesCarryTextSizeStep() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)
        store.readerTheme = .folio
        store.readerTextSizeStep = 2

        #expect(store.selectedReaderThemeResolved.textSizeStep == 2)
        #expect(store.readerThemeResolved(for: .ink).textSizeStep == 2)
    }

    /// A/A taps move one step at a time and stop at -3 and 5, so extra taps don't pile up
    @Test func increaseAndDecreaseStopAtStepLimits() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)

        store.increaseTextSize()
        #expect(store.readerTextSizeStep == 1)

        for _ in 0..<10 { store.decreaseTextSize() }
        #expect(store.readerTextSizeStep == -3)

        for _ in 0..<20 { store.increaseTextSize() }
        #expect(store.readerTextSizeStep == 5)
    }

    /// Tapping the percent label returns text size to the default step 0, and a second store agrees;
    /// the selected preset's edits are not touched (text size is not part of a preset)
    @Test func resetTextSizeReturnsToDefault() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)
        store.updateReaderThemeCustomChanges(for: store.readerTheme) { $0.marginPoints = 40 }
        store.increaseTextSize()
        store.increaseTextSize()

        store.resetTextSize()

        let secondStore = PreferencesStore(userDefaults: userDefaults)
        #expect(store.readerTextSizeStep == 0)
        #expect(secondStore.readerTextSizeStep == 0)
        #expect(store.selectedReaderThemeResolved.marginPoints == 40)
    }

    // MARK: Reader Theme Custom Changes

    /// A fresh UserDefaults suite with nothing saved has no edits for any preset
    @Test func missingThemeCustomChangesLoadAsEmpty() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)

        #expect(store.readerThemeCustomChanges.isEmpty)
    }

    /// A second PreferencesStore on the same UserDefaults sees the edits the first one set,
    /// keyed by the preset's raw value, and only for that preset
    @Test func secondStoreOnSameDefaultsReadsFirstStoresThemeCustomChanges() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let firstStore = PreferencesStore(userDefaults: userDefaults)
        firstStore.replaceReaderThemeCustomChanges(ReaderThemeCustom(fontWeight: .bold), for: .linen)

        let secondStore = PreferencesStore(userDefaults: userDefaults)
        #expect(secondStore.readerThemeCustomChanges[ReaderTheme.linen.rawValue]?.fontWeight == .bold)
        #expect(secondStore.readerThemeCustomChanges[ReaderTheme.ink.rawValue] == nil)
        #expect(secondStore.readerThemeCustomChanges.count == 1)
    }

    /// Saved data that isn't valid JSON is treated as no edits rather than a crash
    @Test func corruptThemeCustomChangesLoadAsEmpty() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        userDefaults.set(Data("not valid json".utf8), forKey: Self.readerThemeCustomChangesKey)

        let store = PreferencesStore(userDefaults: userDefaults)
        #expect(store.readerThemeCustomChanges.isEmpty)
    }

    /// Setting edits through the store's method saves them under the preset's raw value
    @Test func settingThemeCustomChangesStoresThemUnderPresetID() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(fontWeight: .bold), for: .linen)

        #expect(store.readerThemeCustomChanges[ReaderTheme.linen.rawValue]?.fontWeight == .bold)
        #expect(store.readerThemeCustomChanges.count == 1)
    }

    /// Setting edits with nothing changed removes the preset's entry (so no `*` and nothing saved),
    /// and a second store sees it gone
    @Test func settingEmptyThemeCustomChangesRemovesPresetEntry() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let firstStore = PreferencesStore(userDefaults: userDefaults)
        firstStore.replaceReaderThemeCustomChanges(ReaderThemeCustom(fontWeight: .bold), for: .linen)
        firstStore.replaceReaderThemeCustomChanges(ReaderThemeCustom(), for: .linen)

        #expect(firstStore.readerThemeCustomChanges[ReaderTheme.linen.rawValue] == nil)

        let secondStore = PreferencesStore(userDefaults: userDefaults)
        #expect(secondStore.readerThemeCustomChanges.isEmpty)
    }

    /// Picking the preset's own weight means "no change", so it is saved as `nil`;
    /// a weight that differs from the preset is kept, and other edits in the same value are kept
    @Test func presetWeightIsSavedAsNil() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)

        // Ink's own weight (bold) alone: nothing left, so no entry
        #expect(ReaderTheme.ink.fontWeight == .bold)
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(fontWeight: .bold), for: .ink)
        #expect(store.readerThemeCustomChanges[ReaderTheme.ink.rawValue] == nil)

        // regular differs from Ink's bold: kept
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(fontWeight: .regular), for: .ink)
        #expect(store.readerThemeCustomChanges[ReaderTheme.ink.rawValue]?.fontWeight == .regular)

        // Linen's own weight (regular) with a color edit: entry kept, weight cleared
        #expect(ReaderTheme.linen.fontWeight == .regular)
        let darkBackground = Color.Resolved(red: 0.1, green: 0.2, blue: 0.3)
        store.replaceReaderThemeCustomChanges(
            ReaderThemeCustom(backgroundColorDark: darkBackground, fontWeight: .regular),
            for: .linen
        )
        let linenChanges = try #require(store.readerThemeCustomChanges[ReaderTheme.linen.rawValue])
        #expect(linenChanges.fontWeight == nil)
        #expect(linenChanges.backgroundColorDark == darkBackground)
    }

    /// Picking the preset's own font is saved as `nil`; a different font is kept
    @Test func presetFontIsSavedAsNil() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)

        // Folio's own font (Seravek) alone: nothing left, so no entry
        #expect(ReaderTheme.folio.font == .seravek)
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(font: .seravek), for: .folio)
        #expect(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue] == nil)

        // Georgia differs from Folio's Seravek: kept
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(font: .georgia), for: .folio)
        #expect(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue]?.font == .georgia)
    }

    /// Picking the preset's own design is saved as `nil`; a different design is kept,
    /// and other edits in the same value are kept
    @Test func presetDesignIsSavedAsNil() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)

        // Folio's own design (serif) alone: nothing left, so no entry
        #expect(ReaderTheme.folio.fontDesign == .serif)
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(fontDesign: .serif), for: .folio)
        #expect(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue] == nil)

        // default differs from Folio's serif: kept
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(fontDesign: .default), for: .folio)
        #expect(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue]?.fontDesign == .default)

        // Quiet's own design (default) with a font edit: entry kept, design cleared
        #expect(ReaderTheme.quiet.fontDesign == .default)
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(font: .georgia, fontDesign: .default), for: .quiet)
        let quietChanges = try #require(store.readerThemeCustomChanges[ReaderTheme.quiet.rawValue])
        #expect(quietChanges.fontDesign == nil)
        #expect(quietChanges.font == .georgia)
    }

    /// Picking the preset's own line spacing (135) is saved as `nil`; a different value is kept
    @Test func presetLineSpacingIsSavedAsNil() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)

        // Folio's own line spacing alone: nothing left, so no entry
        #expect(ReaderTheme.folio.lineSpacingPercent == 135)
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(lineSpacingPercent: 135), for: .folio)
        #expect(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue] == nil)

        // 150 differs from Folio's 135: kept
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(lineSpacingPercent: 150), for: .folio)
        #expect(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue]?.lineSpacingPercent == 150)
    }

    /// Picking the preset's own margin (24) is saved as `nil`; a different margin is kept,
    /// and other edits in the same value are kept
    @Test func presetMarginIsSavedAsNil() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)

        // Folio's own margin alone: nothing left, so no entry
        #expect(ReaderTheme.folio.marginPoints == 24)
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(marginPoints: 24), for: .folio)
        #expect(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue] == nil)

        // 32 differs from Folio's 24: kept
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(marginPoints: 32), for: .folio)
        #expect(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue]?.marginPoints == 32)

        // Quiet's own margin with a line spacing edit: entry kept, margin cleared
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(lineSpacingPercent: 150, marginPoints: 24),
                                          for: .quiet)
        let quietChanges = try #require(store.readerThemeCustomChanges[ReaderTheme.quiet.rawValue])
        #expect(quietChanges.marginPoints == nil)
        #expect(quietChanges.lineSpacingPercent == 150)
    }

    /// Picking the preset's own spacing (0) is saved as `nil`; a different value is kept,
    /// and each field is cleared on its own
    @Test func presetSpacingIsSavedAsNil() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)

        // Folio's own spacing alone: nothing left, so no entry
        #expect(ReaderTheme.folio.characterSpacingPercent == 0)
        #expect(ReaderTheme.folio.wordSpacingPercent == 0)
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(characterSpacingPercent: 0, wordSpacingPercent: 0),
                                          for: .folio)
        #expect(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue] == nil)

        // character 5 differs from 0: kept; word 0 equals the preset: cleared
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(characterSpacingPercent: 5, wordSpacingPercent: 0),
                                          for: .folio)
        let folioChanges = try #require(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue])
        #expect(folioChanges.characterSpacingPercent == 5)
        #expect(folioChanges.wordSpacingPercent == nil)
    }

    // MARK: Editing One Field

    /// Each edit changes one field and keeps the preset's other edits
    @Test func updateChangesOneFieldAndKeepsOthers() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)

        store.updateReaderThemeCustomChanges(for: .folio) { $0.font = .georgia }
        store.updateReaderThemeCustomChanges(for: .folio) { $0.marginPoints = 40 }

        let folioChanges = try #require(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue])
        #expect(folioChanges.font == .georgia)
        #expect(folioChanges.marginPoints == 40)
    }

    /// Clearing a field (the row's undo arrow) or setting it back to the preset's value removes
    /// that edit; when nothing is left the preset has no entry
    @Test func updateBackToPresetRemovesTheEdit() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)
        store.updateReaderThemeCustomChanges(for: .folio) { $0.font = .georgia }
        store.updateReaderThemeCustomChanges(for: .folio) { $0.marginPoints = 40 }

        // undo arrow on the Font row
        store.updateReaderThemeCustomChanges(for: .folio) { $0.font = nil }
        #expect(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue]?.font == nil)
        #expect(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue]?.marginPoints == 40)

        // slider dragged back to Folio's own 24
        store.updateReaderThemeCustomChanges(for: .folio) { $0.marginPoints = 24 }
        #expect(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue] == nil)
    }

    /// Reset removes one preset's edits only; other presets and the text size step stay
    @Test func resetRemovesOnlyThatPreset() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)
        store.updateReaderThemeCustomChanges(for: .folio) { $0.font = .georgia }
        store.updateReaderThemeCustomChanges(for: .ink) { $0.lineSpacingPercent = 160 }
        store.readerTextSizeStep = 2

        store.resetReaderThemeCustomChanges(for: .folio)

        #expect(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue] == nil)
        #expect(store.readerThemeCustomChanges[ReaderTheme.ink.rawValue]?.lineSpacingPercent == 160)
        #expect(store.readerTextSizeStep == 2)
        #expect(PreferencesStore(userDefaults: userDefaults).readerThemeCustomChanges[ReaderTheme.folio.rawValue] == nil)
    }

    // MARK: Resolved Reader Theme

    /// With no changes saved, every preset resolves to its own values
    @Test(arguments: ReaderTheme.allCases)
    func resolvedThemeWithoutChangesMatchesPreset(preset: ReaderTheme) throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)
        let resolved = store.readerThemeResolved(for: preset)

        #expect(resolved.basePreset == preset)
        #expect(resolved.customizedPreset == nil)
        #expect(resolved.fontDesign == preset.fontDesign)
        #expect(resolved.fontWeight == preset.fontWeight)
        #expect(resolved.backgroundColor == preset.backgroundColor)
        #expect(resolved.primaryTextColor == preset.primaryTextColor)
        #expect(resolved.secondaryTextColor == preset.secondaryTextColor)
    }

    /// A preset resolves with its own changes and never with another preset's
    @Test func resolvedThemeAppliesOnlyThatPresetsChanges() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(fontWeight: .regular), for: .ink)

        let ink = store.readerThemeResolved(for: .ink)
        #expect(ink.customizedPreset?.fontWeight == .regular)
        #expect(ink.fontWeight == .regular)

        let linen = store.readerThemeResolved(for: .linen)
        #expect(linen.customizedPreset == nil)
        #expect(linen.fontWeight == ReaderTheme.linen.fontWeight)
    }

    /// The selected resolved theme follows `readerTheme`, and switching back
    /// brings that preset's changes back
    @Test func selectedResolvedThemeFollowsReaderTheme() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let preferencesStore = PreferencesStore(userDefaults: userDefaults)
        preferencesStore.replaceReaderThemeCustomChanges(ReaderThemeCustom(fontWeight: .bold), for: .linen)

        preferencesStore.readerTheme = .ink
        #expect(preferencesStore.selectedReaderThemeResolved.basePreset == .ink)
        #expect(preferencesStore.selectedReaderThemeResolved.fontWeight == .bold)

        preferencesStore.readerTheme = .linen
        #expect(preferencesStore.selectedReaderThemeResolved.basePreset == .linen)
        #expect(preferencesStore.selectedReaderThemeResolved.fontWeight == .bold)
    }

    /// A preset with changes is named with a `*`; presets without changes are not
    @Test func resolvedDisplayNameMarksCustomizedPreset() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(fontWeight: .regular), for: .ink)

        #expect(String(localized: store.readerThemeResolved(for: .ink).displayName) == "Ink*")
        #expect(String(localized: store.readerThemeResolved(for: .linen).displayName) == "Linen")
    }

    /// Clearing a preset's changes removes its `*`
    @Test func clearedChangesRemoveDisplayNameMarker() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(fontWeight: .regular), for: .ink)
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(), for: .ink)

        #expect(String(localized: store.readerThemeResolved(for: .ink).displayName) == "Ink")
    }

    // MARK: Sync Annotations to iCloud

    /// Nothing saved means sync is on: existing installs and fresh installs both start syncing
    @Test func missingSyncAnnotationsSettingReadsAsOn() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)

        #expect(store.syncAnnotationsToICloud)
    }

    /// Turning sync off is saved; AppEnvironment reads it on the next launch through a new store
    @Test func secondStoreReadsSyncAnnotationsOff() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let writer = PreferencesStore(userDefaults: userDefaults)
        writer.syncAnnotationsToICloud = false
        let reader = PreferencesStore(userDefaults: userDefaults)

        #expect(reader.syncAnnotationsToICloud == false)
        #expect(userDefaults.object(forKey: Self.syncAnnotationsToICloudKey) as? Bool == false)
    }

    // MARK: iCloud Key-Value Sync

    /// Each Appearance setting is written to the iCloud key-value store under the same key and
    /// with the same value as its UserDefaults copy
    @Test func appearanceChangesReachUbiquitousStore() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore()

        let store = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)
        store.readerTheme = .ink
        store.preferredColorScheme = .dark
        store.readerTextSizeStep = 2
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(fontWeight: .regular), for: .ink)

        #expect(ubiquitousStore.values[Self.readerThemeKey] as? String == "ink")
        #expect(ubiquitousStore.values[Self.preferredColorSchemeKey] as? String == "dark")
        #expect(ubiquitousStore.values[Self.readerTextSizeStepKey] as? Int == 2)
        let customChanges = try #require(ubiquitousStore.values[Self.readerThemeCustomChangesKey] as? Data)
        #expect(customChanges == userDefaults.data(forKey: Self.readerThemeCustomChangesKey))
    }

    /// Reader position and the annotation sync choice belong to this device; neither is synced
    @Test func deviceLocalSettingsStayOffUbiquitousStore() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore()

        let store = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)
        store.readerPosition = testPosition()
        store.syncAnnotationsToICloud = false
        store.showListenMode = false
        store.listenVoice = .paul
        store.listenRate = 1.5

        #expect(ubiquitousStore.values.isEmpty)
    }

    /// Loading saved settings at launch writes nothing back; otherwise every launch would push
    /// this device's values to iCloud over newer ones from another device
    @Test func loadingSavedSettingsWritesNothing() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        userDefaults.set("ink", forKey: Self.readerThemeKey)
        userDefaults.set("dark", forKey: Self.preferredColorSchemeKey)
        userDefaults.set(2, forKey: Self.readerTextSizeStepKey)
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore()

        let store = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)

        #expect(store.readerTheme == .ink)
        #expect(store.readerTextSizeStep == 2)
        #expect(ubiquitousStore.values.isEmpty)
    }

    // MARK: Applying Changes From Other Devices

    /// values another device synced after launch update the properties and this device's
    /// UserDefaults copy
    @Test func ubiquitousChangesUpdatePropertiesAndUserDefaults() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        let customChanges = try JSONEncoder().encode([ReaderTheme.ink.rawValue: ReaderThemeCustom(fontWeight: .regular)])
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore()
        let store = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)
        ubiquitousStore.receiveRemoteValue("ink", forKey: Self.readerThemeKey)
        ubiquitousStore.receiveRemoteValue("dark", forKey: Self.preferredColorSchemeKey)
        ubiquitousStore.receiveRemoteValue(3, forKey: Self.readerTextSizeStepKey)
        ubiquitousStore.receiveRemoteValue(customChanges, forKey: Self.readerThemeCustomChangesKey)

        store.applyUbiquitousChanges(forKeys: [Self.readerThemeKey,
                                               Self.preferredColorSchemeKey,
                                               Self.readerTextSizeStepKey,
                                               Self.readerThemeCustomChangesKey])

        #expect(store.readerTheme == .ink)
        #expect(store.preferredColorScheme == .dark)
        #expect(store.readerTextSizeStep == 3)
        #expect(store.readerThemeCustomChanges[ReaderTheme.ink.rawValue] == ReaderThemeCustom(fontWeight: .regular))
        #expect(userDefaults.string(forKey: Self.readerThemeKey) == "ink")
        #expect(userDefaults.string(forKey: Self.preferredColorSchemeKey) == "dark")
        #expect(userDefaults.integer(forKey: Self.readerTextSizeStepKey) == 3)
        #expect(userDefaults.data(forKey: Self.readerThemeCustomChangesKey) != nil)
    }

    /// applying another device's values never writes them back to the key-value store
    @Test func ubiquitousChangesAreNotWrittenBack() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore(values: [
            Self.readerThemeKey: "ink",
            Self.readerTextSizeStepKey: 3
        ])
        let store = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)

        store.applyUbiquitousChanges(forKeys: [Self.readerThemeKey, Self.readerTextSizeStepKey])

        #expect(ubiquitousStore.writeCount == 0)

        // local changes after applying still sync
        store.readerTextSizeStep = 4
        #expect(ubiquitousStore.values[Self.readerTextSizeStepKey] as? Int == 4)
    }

    /// another device's values pass the same checks as saved ones: an unknown theme or scheme
    /// (e.g. from a newer app version) keeps the current value; text size is clamped; keys this
    /// store doesn't sync are ignored
    @Test func invalidUbiquitousChangesKeepCurrentValues() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        userDefaults.set("folio", forKey: Self.readerThemeKey)
        userDefaults.set("light", forKey: Self.preferredColorSchemeKey)
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore(values: [
            Self.readerThemeKey: "not-a-theme",
            Self.preferredColorSchemeKey: 42,
            Self.readerTextSizeStepKey: 99,
            Self.readerPositionKey: "ignored"
        ])
        let store = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)

        store.applyUbiquitousChanges(forKeys: [Self.readerThemeKey,
                                               Self.preferredColorSchemeKey,
                                               Self.readerTextSizeStepKey,
                                               Self.readerPositionKey])

        #expect(store.readerTheme == .folio)
        #expect(store.preferredColorScheme == .light)
        #expect(store.readerTextSizeStep == ReaderThemeResolved.textSizeStepRange.upperBound)
        #expect(store.readerPosition == nil)
    }

    // MARK: Listening for Changes From Other Devices
    // Posting on the main thread to a `queue: .main` observer runs it before `post` returns,
    // so these tests check right after posting

    /// iCloud's change notification applies the keys it lists
    @Test func externalChangeNotificationAppliesChangedKeys() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore()
        let store = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)
        ubiquitousStore.receiveRemoteValue("ink", forKey: Self.readerThemeKey)

        postExternalChange(from: ubiquitousStore,
                           reason: NSUbiquitousKeyValueStoreServerChange,
                           keys: [Self.readerThemeKey])

        #expect(store.readerTheme == .ink)
    }

    /// a quota-violation notification reports this device's rejected writes, not new values
    @Test func quotaViolationNotificationIsIgnored() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore()
        let store = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)
        ubiquitousStore.receiveRemoteValue("ink", forKey: Self.readerThemeKey)

        postExternalChange(from: ubiquitousStore,
                           reason: NSUbiquitousKeyValueStoreQuotaViolationChange,
                           keys: [Self.readerThemeKey])

        #expect(store.readerTheme == .default)
    }

    /// launch asks iCloud for the latest values once; with no key-value store, nothing is asked
    @Test func initRequestsLatestValuesOnce() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore()

        _ = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)

        #expect(ubiquitousStore.synchronizeCount == 1)
    }

    // MARK: Reading iCloud at Launch

    /// A fresh install (empty UserDefaults) adopts the values iCloud already holds at launch.
    /// iCloud's change notification only reports values that arrive after launch, so without
    /// this read a reinstall keeps the defaults
    @Test func launchAdoptsICloudValuesOnFreshInstall() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        let customChanges = try JSONEncoder().encode([ReaderTheme.ink.rawValue: ReaderThemeCustom(fontWeight: .regular)])
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore(values: [
            Self.readerThemeKey: "ink",
            Self.preferredColorSchemeKey: "dark",
            Self.readerTextSizeStepKey: 3,
            Self.readerThemeCustomChangesKey: customChanges
        ])

        let store = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)

        #expect(store.readerTheme == .ink)
        #expect(store.preferredColorScheme == .dark)
        #expect(store.readerTextSizeStep == 3)
        #expect(store.readerThemeCustomChanges[ReaderTheme.ink.rawValue] == ReaderThemeCustom(fontWeight: .regular))
        #expect(userDefaults.string(forKey: Self.readerThemeKey) == "ink")
        #expect(userDefaults.integer(forKey: Self.readerTextSizeStepKey) == 3)
        #expect(ubiquitousStore.writeCount == 0)
    }

    /// iCloud's value wins over this device's saved copy at launch. The key-value store keeps
    /// this device's own writes locally until they upload, so it is never older than UserDefaults
    @Test func launchPrefersICloudValueOverSavedValue() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        userDefaults.set("folio", forKey: Self.readerThemeKey)
        userDefaults.set(1, forKey: Self.readerTextSizeStepKey)
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore(values: [Self.readerThemeKey: "ink"])

        let store = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)

        #expect(store.readerTheme == .ink)
        // keys iCloud doesn't have keep the saved value
        #expect(store.readerTextSizeStep == 1)
    }

    /// With Sync Appearance off, launch ignores iCloud and keeps this device's saved values
    @Test func launchWithSyncAppearanceOffKeepsSavedValues() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        userDefaults.set(false, forKey: Self.syncAppearanceToICloudKey)
        userDefaults.set("folio", forKey: Self.readerThemeKey)
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore(values: [Self.readerThemeKey: "ink"])

        let store = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)

        #expect(store.readerTheme == .folio)
        #expect(ubiquitousStore.writeCount == 0)
    }

    // MARK: Sync Appearance to iCloud

    /// Off: local changes stay on this device. The choice itself is saved (device-local) and
    /// defaults to on
    @Test func syncAppearanceOffWritesNothingToUbiquitousStore() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore()

        let store = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)
        #expect(store.syncAppearanceToICloud)
        store.syncAppearanceToICloud = false
        store.readerTheme = .ink
        store.readerTextSizeStep = 2

        #expect(ubiquitousStore.writeCount == 0)
        #expect(userDefaults.string(forKey: Self.readerThemeKey) == "ink")
        #expect(PreferencesStore(userDefaults: userDefaults).syncAppearanceToICloud == false)
    }

    /// Off: other devices' changes are ignored
    @Test func syncAppearanceOffIgnoresExternalChanges() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        userDefaults.set(false, forKey: Self.syncAppearanceToICloudKey)
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore(values: [Self.readerThemeKey: "ink"])
        let store = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)

        postExternalChange(from: ubiquitousStore,
                           reason: NSUbiquitousKeyValueStoreServerChange,
                           keys: [Self.readerThemeKey])

        #expect(store.readerTheme == .default)
    }

    /// Turning sync on adopts every value iCloud already has, and sends this device's value
    /// for each key iCloud doesn't have yet
    @Test func turningSyncAppearanceOnAdoptsICloudValuesAndSendsMissingOnes() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        userDefaults.set(false, forKey: Self.syncAppearanceToICloudKey)
        userDefaults.set(2, forKey: Self.readerTextSizeStepKey)
        let ubiquitousStore = InMemoryUbiquitousKeyValueStore(values: [Self.readerThemeKey: "ink"])
        let store = PreferencesStore(userDefaults: userDefaults, ubiquitousStore: ubiquitousStore)

        store.syncAppearanceToICloud = true

        #expect(store.readerTheme == .ink)
        #expect(ubiquitousStore.values[Self.readerThemeKey] as? String == "ink")
        #expect(ubiquitousStore.values[Self.readerTextSizeStepKey] as? Int == 2)
        #expect(ubiquitousStore.values[Self.preferredColorSchemeKey] as? String == PreferredColorScheme.default.rawValue)
        #expect(ubiquitousStore.values[Self.readerThemeCustomChangesKey] as? Data != nil)
    }

    // MARK: Previewing Draft Changes

    /// With no draft, a preview is the same theme the rest of the app is using
    @Test func previewWithoutDraftMatchesSavedTheme() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(characterSpacingPercent: 5), for: .folio)

        #expect(store.readerThemeResolved(for: .folio, previewing: nil) == store.readerThemeResolved(for: .folio))
    }

    /// A draft replaces the saved changes in the preview; the text size step still applies
    @Test func previewUsesDraftInsteadOfSavedChanges() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)
        store.readerTextSizeStep = 2
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(characterSpacingPercent: 5), for: .folio)

        let preview = store.readerThemeResolved(for: .folio,
                                                previewing: ReaderThemeCustom(characterSpacingPercent: 12))

        #expect(preview.characterSpacingPercent == 12)
        #expect(preview.textSizeStep == 2)
    }

    /// Previewing a draft saves nothing: the store and a later launch still see the old value
    @Test func previewDoesNotSaveDraft() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)
        store.replaceReaderThemeCustomChanges(ReaderThemeCustom(characterSpacingPercent: 5), for: .folio)

        _ = store.readerThemeResolved(for: .folio,
                                      previewing: ReaderThemeCustom(characterSpacingPercent: 12))

        #expect(store.readerThemeCustomChanges[ReaderTheme.folio.rawValue]?.characterSpacingPercent == 5)
        let secondStore = PreferencesStore(userDefaults: userDefaults)
        #expect(secondStore.readerThemeCustomChanges[ReaderTheme.folio.rawValue]?.characterSpacingPercent == 5)
    }

    // MARK: Default Search Scope

    /// The chosen default survives a relaunch (a second store on the same defaults)
    @Test func defaultSearchScopeIsSavedAndReloaded() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let firstStore = PreferencesStore(userDefaults: userDefaults)
        firstStore.defaultSearchScope = .annotations

        let secondStore = PreferencesStore(userDefaults: userDefaults)
        #expect(secondStore.defaultSearchScope == .annotations)
    }

    /// A stored value this version doesn't know (e.g. from a newer build) falls back to All
    @Test func unknownStoredSearchScopeFallsBackToAll() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        userDefaults.set("everything", forKey: "net.brandonthomas.SwiftBible.defaultSearchScope")

        let store = PreferencesStore(userDefaults: userDefaults)

        #expect(store.defaultSearchScope == .all)
    }

    // MARK: Listen Mode (step 13a)

    /// Fresh install: Listen Mode shown, Martha, normal speed
    @Test func listenDefaults() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let store = PreferencesStore(userDefaults: userDefaults)

        #expect(store.showListenMode)
        #expect(store.listenVoice == .martha)
        #expect(store.listenRate == 1)
    }

    /// All three survive a relaunch (a second store on the same defaults)
    @Test func listenSettingsAreSavedAndReloaded() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))

        let firstStore = PreferencesStore(userDefaults: userDefaults)
        firstStore.showListenMode = false
        firstStore.listenVoice = .heath
        firstStore.listenRate = 1.25

        let secondStore = PreferencesStore(userDefaults: userDefaults)
        #expect(!secondStore.showListenMode)
        #expect(secondStore.listenVoice == .heath)
        #expect(secondStore.listenRate == 1.25)
    }

    /// A voice this version doesn't bundle falls back to Martha; a saved rate outside
    /// `ListenAudioOutput.rateRange` is pulled to the nearest end
    @Test func invalidListenSettingsFallBack() throws {
        let suiteName = UUID().uuidString
        defer { UserDefaults().removePersistentDomain(forName: suiteName) }
        let userDefaults = try #require(UserDefaults(suiteName: suiteName))
        userDefaults.set("Gabriel", forKey: "net.brandonthomas.SwiftBible.listenVoice")
        userDefaults.set(Float(3), forKey: "net.brandonthomas.SwiftBible.listenRate")

        let store = PreferencesStore(userDefaults: userDefaults)

        #expect(store.listenVoice == .martha)
        #expect(store.listenRate == 2)
    }

    // MARK: Private Helpers

    /// Posts the notification `NSUbiquitousKeyValueStore` sends when another device's values arrive
    private func postExternalChange(from ubiquitousStore: InMemoryUbiquitousKeyValueStore,
                                    reason: Int,
                                    keys: [String]) {
        NotificationCenter.default.post(name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                        object: ubiquitousStore,
                                        userInfo: [NSUbiquitousKeyValueStoreChangeReasonKey: reason,
                                                   NSUbiquitousKeyValueStoreChangedKeysKey: keys])
    }

    private func testPosition() -> ReaderPosition {
        ReaderPosition(translationID: 1849, bookCode: "JHN", chapter: 3)
    }
}
