//
//  PreferencesStore.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-10-23.
//

import Foundation
import OSLog

/// Stores various app preferences/defaults
///
/// - ReaderPosition
@Observable
final class PreferencesStore {

    // MARK: Properties (UserDefaults)
    // Each automatically calls UserDefaults.set/remove on any modification

    /// Last-used reader position (if any)
    var readerPosition: ReaderPosition? {
        didSet {
            if let readerPosition {
                // we have a value; try to encode + save it
                do {
                    let data = try JSONEncoder().encode(readerPosition)
                    userDefaults.set(data, forKey: Self.readerPositionKey)
                } catch {
                    Self.logger.error("PreferencesStore: readerPosition failed to encode: \(error.localizedDescription)")
                }
            } else {
                userDefaults.removeObject(forKey: Self.readerPositionKey)
            }
        }
    }

    /// Listen Mode enabled/disabled
    var showListenMode: Bool = true {
        didSet {
            userDefaults.set(showListenMode, forKey: Self.showListenModeKey)
        }
    }

    /// Last used Listen Mode voice
    var listenVoice: ListenVoice = .default {
        didSet {
            userDefaults.set(listenVoice.rawValue, forKey: Self.listenVoiceKey)
        }
    }

    /// Last used Listen playback rate
    var listenRate: Float = 1 {
        didSet {
            userDefaults.set(listenRate, forKey: Self.listenRateKey)
        }
    }

    /// Whether to automatically move to next chapter when Listen finishes current one
    var listenAutoAdvanceChapter: Bool = true {
        didSet {
            userDefaults.set(listenAutoAdvanceChapter, forKey: Self.listenAutoAdvanceChapterKey)
        }
    }

    /// Whether to automatically scroll the view to the currently-read verse
    var listenAutoScroll: Bool = true {
        didSet {
            userDefaults.set(listenAutoScroll, forKey: Self.listenAutoScrollKey)
        }
    }

    /// Configured reader theme
    var readerTheme: ReaderTheme = .default {
        didSet {
            userDefaults.set(readerTheme.rawValue, forKey: Self.readerThemeKey)
            writeToUbiquitousStore(readerTheme.rawValue, forKey: Self.readerThemeKey)
        }
    }

    /// User tweaks to a specific ReaderTheme preset
    var readerThemeCustomChanges: [String: ReaderThemeCustom] = [:] {
        didSet {
            do {
                let data = try JSONEncoder().encode(readerThemeCustomChanges)
                userDefaults.set(data, forKey: Self.readerThemeCustomChangesKey)
                writeToUbiquitousStore(data, forKey: Self.readerThemeCustomChangesKey)
            } catch {
                Self.logger.error("PreferencesStore: readerThemeCustomChanges failed to encode: \(error.localizedDescription)")
            }
        }
    }

    /// Configured reader text size step increment
    var readerTextSizeStep: Int = 0 {
        didSet {
            userDefaults.set(readerTextSizeStep, forKey: Self.readerTextSizeStepKey)
            writeToUbiquitousStore(readerTextSizeStep, forKey: Self.readerTextSizeStepKey)
        }
    }

    /// Configured color scheme preference (light/dark/system)
    var preferredColorScheme: PreferredColorScheme = .default {
        didSet {
            userDefaults.set(preferredColorScheme.rawValue, forKey: Self.preferredColorSchemeKey)
            writeToUbiquitousStore(preferredColorScheme.rawValue, forKey: Self.preferredColorSchemeKey)
        }
    }

    /// Whether LibraryStore is synced to iCloud or stored locally only
    var syncAnnotationsToICloud: Bool = true {
        didSet {
            userDefaults.set(syncAnnotationsToICloud, forKey: Self.syncAnnotationsToICloudKey)
        }
    }

    /// Whether Appearance settings are synced to iCloud or stored locally only
    var syncAppearanceToICloud: Bool = true {
        didSet {
            userDefaults.set(syncAppearanceToICloud, forKey: Self.syncAppearanceToICloudKey)
            if syncAppearanceToICloud {
                applyUbiquitousChanges(forKeys: Self.appearanceKeys)
                // send the ones that iCloud lacks if needed
                if ubiquitousStore?.object(forKey: Self.readerThemeKey) == nil {
                    writeToUbiquitousStore(readerTheme.rawValue,
                                           forKey: Self.readerThemeKey)
                }
                if ubiquitousStore?.object(forKey: Self.preferredColorSchemeKey) == nil {
                    writeToUbiquitousStore(preferredColorScheme.rawValue,
                                           forKey: Self.preferredColorSchemeKey)
                }
                if ubiquitousStore?.object(forKey: Self.readerTextSizeStepKey) == nil {
                    writeToUbiquitousStore(readerTextSizeStep,
                                           forKey: Self.readerTextSizeStepKey)
                }
                if ubiquitousStore?.object(forKey: Self.readerThemeCustomChangesKey) == nil,
                   let data = try? JSONEncoder().encode(readerThemeCustomChanges) {
                    writeToUbiquitousStore(data,
                                           forKey: Self.readerThemeCustomChangesKey)
                }
            }
        }
    }

    /// If true, ReaderView will temporarily disable device Auto-Lock while focused
    var disableReaderAutoLock: Bool {
        didSet {
            userDefaults.set(disableReaderAutoLock, forKey: Self.disableReaderAutoLockKey)
        }
    }

    ///
    var defaultSearchScope: SearchScope = .all {
        didSet {
            userDefaults.set(defaultSearchScope.rawValue, forKey: Self.defaultSearchScopeKey)
        }
    }

    // MARK: Properties (NOT Persisted)

    /// Resolved ReaderTheme for the currently selected preset + all its user customizations
    var selectedReaderThemeResolved: ReaderThemeResolved {
        self.readerThemeResolved(for: readerTheme)
    }

    // MARK: Properties (Private)

    /// Change store for ubiquitous changes
    private let ubiquitousStore: (any UbiquitousKeyValueStoring)?

    private static var appearanceKeys: [String] {
        [Self.preferredColorSchemeKey,
         Self.readerThemeKey,
         Self.readerThemeCustomChangesKey,
         Self.readerTextSizeStepKey]
    }

    /// Are we currently applying another device's values?
    @ObservationIgnored
    private var isApplyingUbiquitousChanges = false

    /// Used for ubiquitous store change observer
    @ObservationIgnored
    private var observerToken: (any NSObjectProtocol)?

    /// Provided UserDefaults instance
    private let userDefaults: UserDefaults

    /// Stable UserDefaults key for ReaderPosition storage
    private static let readerPositionKey = "net.brandonthomas.SwiftBible.readerPosition"

    /// Stable UserDefaults key for showListenMode storage
    private static let showListenModeKey = "net.brandonthomas.SwiftBible.showListenMode"

    /// Stable UserDefaults key for listenVoice storage
    private static let listenVoiceKey = "net.brandonthomas.SwiftBible.listenVoice"

    /// Stable UserDefaults key for listenRate storage
    private static let listenRateKey = "net.brandonthomas.SwiftBible.listenRate"

    /// Stable UserDefaults key for listenAutoAdvanceChapter storage
    private static let listenAutoAdvanceChapterKey = "net.brandonthomas.SwiftBible.listenAutoAdvanceChapter"

    /// Stable UserDefaults key for listenAutoScroll storage
    private static let listenAutoScrollKey = "net.brandonthomas.SwiftBible.listenAutoScroll"

    /// Stable UserDefaults key for ReaderTheme storage
    private static let readerThemeKey = "net.brandonthomas.SwiftBible.readerTheme"

    /// Stable UserDefaults key for storing ReaderThemeCustom changes
    private static let readerThemeCustomChangesKey = "net.brandonthomas.SwiftBible.readerThemeCustomChanges"

    /// Stable UserDefaults key for preferred reader text size step storage
    private static let readerTextSizeStepKey = "net.brandonthomas.SwiftBible.readerTextSizeStep"

    /// Stable UserDefaults key for preferred ColorScheme storage
    private static let preferredColorSchemeKey = "net.brandonthomas.SwiftBible.preferredColorScheme"

    /// Stable UserDefaults key for Library iCloud syncing storage
    private static let syncAnnotationsToICloudKey = "net.brandonthomas.SwiftBible.syncAnnotationsToICloud"

    /// Stable UserDefaults key for Appearance settings' iCloud syncing storage
    private static let syncAppearanceToICloudKey = "net.brandonthomas.SwiftBible.syncAppearanceToICloud"

    /// Stable UserDefaults key for storage of Reader AutoLock preference
    static let disableReaderAutoLockKey = "net.brandonthomas.SwiftBible.disableReaderAutoLock"

    /// Stable UserDefaults key for storage of default SearchScope preference
    private static let defaultSearchScopeKey = "net.brandonthomas.SwiftBible.defaultSearchScope"

    private static let logger = Logger(subsystem: "SwiftBible", category: "PreferencesStore")

    // MARK: Init

    /// Stores UserDefaults in-instance and tries to load any saved preferences
    init(userDefaults: UserDefaults,
         ubiquitousStore: (any UbiquitousKeyValueStoring)? = nil) {
        // try to retrieve any saved elements
        // Last Reader position
        if let savedPositionData = userDefaults.data(forKey: Self.readerPositionKey),
           let savedPosition = try? JSONDecoder().decode(ReaderPosition.self, from: savedPositionData) {
            self.readerPosition = savedPosition
        }

        // Show Listen Mode
        // Do not use userDefaults.bool(); this defaults to false when missing
        let showListenMode = userDefaults.object(forKey: Self.showListenModeKey) as? Bool
        self.showListenMode = showListenMode ?? true

        // Listen Voice
        if let listenVoiceString = userDefaults.string(forKey: Self.listenVoiceKey),
           let listenVoice = ListenVoice(rawValue: listenVoiceString) {
            self.listenVoice = listenVoice
        }

        // Listen speech rate
        if let listenRate = userDefaults.object(forKey: Self.listenRateKey) as? Float {
            let clampedRate = min(
                max(listenRate, ListenAudioOutput.rateRange.lowerBound),
                ListenAudioOutput.rateRange.upperBound)
            self.listenRate = clampedRate
        }

        // Listen auto-advance chapter
        // Do not use userDefaults.bool(); this defaults to false when missing
        let listenAutoAdvanceChapter = userDefaults.object(forKey: Self.listenAutoAdvanceChapterKey) as? Bool
        self.listenAutoAdvanceChapter = listenAutoAdvanceChapter ?? true

        // Listen auto-scroll
        // Do not use userDefaults.bool(); this defaults to false when missing
        let listenAutoScroll = userDefaults.object(forKey: Self.listenAutoScrollKey) as? Bool
        self.listenAutoScroll = listenAutoScroll ?? true

        // Theme preset
        if let savedThemeString = userDefaults.string(forKey: Self.readerThemeKey),
           let savedTheme = ReaderTheme.preset(withID: savedThemeString) {
            self.readerTheme = savedTheme
        }

        // Theme preset customizations
        if let savedThemeCustomChangesData = userDefaults.data(forKey: Self.readerThemeCustomChangesKey),
           let savedThemeCustomChanges = try? JSONDecoder().decode([String: ReaderThemeCustom].self,
                                                                   from: savedThemeCustomChangesData) {
            self.readerThemeCustomChanges = savedThemeCustomChanges
        }

        // System Color Scheme
        if let preferredColorSchemeString = userDefaults.string(forKey: Self.preferredColorSchemeKey),
           let preferredColorScheme = PreferredColorScheme.scheme(withID: preferredColorSchemeString) {
            self.preferredColorScheme = preferredColorScheme
        }

        // Text size
        let readerTextSizeStep = userDefaults.integer(forKey: Self.readerTextSizeStepKey)
        let readerTextSizeStepClamped = min( // clamp as a sanity check
            max(readerTextSizeStep, ReaderThemeResolved.textSizeStepRange.lowerBound),
            ReaderThemeResolved.textSizeStepRange.upperBound
        )
        self.readerTextSizeStep = readerTextSizeStepClamped

        // LibraryStore iCloud Sync
        // Do not use userDefaults.bool(); this defaults to false when missing
        let syncAnnotations = userDefaults.object(forKey: Self.syncAnnotationsToICloudKey) as? Bool
        self.syncAnnotationsToICloud = syncAnnotations ?? true

        // Appearance Settings iCloud Sync
        // Do not use userDefaults.bool(); this defaults to false when missing
        let syncAppearance = userDefaults.object(forKey: Self.syncAppearanceToICloudKey) as? Bool
        self.syncAppearanceToICloud = syncAppearance ?? true

        // Reader Auto-Lock
        // OK to use .bool() here because default false is what we want
        self.disableReaderAutoLock = userDefaults.bool(forKey: Self.disableReaderAutoLockKey)

        // Default Search Scope
        if let defaultSearchScopeString = userDefaults.string(forKey: Self.defaultSearchScopeKey),
           let defaultSearchScope = SearchScope(rawValue: defaultSearchScopeString) {
            self.defaultSearchScope = defaultSearchScope
        }

        // lastly...
        // run this last AFTER above userDefaults checks so we don't override them
        self.userDefaults = userDefaults
        self.ubiquitousStore = ubiquitousStore

        // register after all stored properties are set; the closure captures self
        if let ubiquitousStore {
            observerToken = NotificationCenter.default.addObserver(
                forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                object: ubiquitousStore,
                queue: OperationQueue.main
            ) { [weak self] note in // NotifCenter keeps closure until removeObserver(); make weak so deinit works
                let reason = note.userInfo?[NSUbiquitousKeyValueStoreChangeReasonKey] as? Int
                guard reason != NSUbiquitousKeyValueStoreQuotaViolationChange,
                      let keys = note.userInfo?[NSUbiquitousKeyValueStoreChangedKeysKey] as? [String] else { return }
                MainActor.assumeIsolated {
                    self?.applyUbiquitousChanges(forKeys: keys)
                }
            }
            ubiquitousStore.synchronize()

            // Immediately apply iCloud's value (was failing to show cloud theme after reinstall)
            applyUbiquitousChanges(forKeys: Self.appearanceKeys)
        }
    }

    /// Cleanup
    isolated deinit {
        if let observerToken {
            NotificationCenter.default.removeObserver(observerToken)
        }
    }

    // MARK: Functions (ReaderTheme)

    /// Returns a resolved ReaderTheme for a given preset + all its user customizations
    func readerThemeResolved(for preset: ReaderTheme) -> ReaderThemeResolved {
        ReaderThemeResolved(basePreset: preset,
                            customizedPreset: readerThemeCustomChanges[preset.rawValue],
                            textSizeStep: readerTextSizeStep)
    }

    /// Returns a resolved ReaderTheme for a given preset + a given set of user customizations
    func readerThemeResolved(for preset: ReaderTheme,
                             previewing draft: ReaderThemeCustom?) -> ReaderThemeResolved {
        if let draft {
            ReaderThemeResolved(basePreset: preset,
                                customizedPreset: draft,
                                textSizeStep: readerTextSizeStep)
        } else {
            readerThemeResolved(for: preset)
        }
    }

    /// Apply modified custom changes (skip unmodified options)
    ///
    /// Starts from nothing + overrides ALL customizations for a given base preset
    func replaceReaderThemeCustomChanges(_ changes: ReaderThemeCustom,
                                         for preset: ReaderTheme) {
        // clean up changes before saving
        var stagedChanges = changes
        let key = preset.rawValue

        // if we have a font preference & it's equal to preset, then do not override
        if let stagedCustomFont = stagedChanges.font,
           stagedCustomFont == preset.font {
            stagedChanges.font = nil
        }

        // if we have a design preference & it's equal to preset, then do not override
        if let stagedCustomFontDesign = stagedChanges.fontDesign,
           stagedCustomFontDesign == preset.fontDesign {
            stagedChanges.fontDesign = nil
        }

        // if we have a weight preference & it's equal to preset, then do not override
        if let stagedCustomFontWeight = stagedChanges.fontWeight,
           stagedCustomFontWeight == preset.fontWeight {
            stagedChanges.fontWeight = nil
        }

        // if we have a line spacing preference & it's equal to preset, then do not override
        if let stagedCustomLineSpacing = stagedChanges.lineSpacingPercent,
           stagedCustomLineSpacing == preset.lineSpacingPercent {
            stagedChanges.lineSpacingPercent = nil
        }

        // if we have a margin preference & it's equal to preset, then do not override
        if let stagedCustomMargin = stagedChanges.marginPoints,
           stagedCustomMargin == preset.marginPoints {
            stagedChanges.marginPoints = nil
        }

        // if we have a character spacing preference & it's equal to preset, then do not override
        if let stagedCustomCharacterSpacing = stagedChanges.characterSpacingPercent,
           stagedCustomCharacterSpacing == preset.characterSpacingPercent {
            stagedChanges.characterSpacingPercent = nil
        }

        // if we have a word spacing preference & it's equal to preset, then do not override
        if let stagedCustomWordSpacing = stagedChanges.wordSpacingPercent,
           stagedCustomWordSpacing == preset.wordSpacingPercent {
            stagedChanges.wordSpacingPercent = nil
        }

        // if every field is still nil (no changes), clear and exit
        guard stagedChanges.isCustomized else {
            readerThemeCustomChanges[key] = nil
            return
        }

        readerThemeCustomChanges[key] = stagedChanges
    }

    /// Updates one or more existing custom changes for a base preset
    ///
    /// Does NOT replace the entire preset's customizations like `replaceReaderThemeCustomChanges` does
    func updateReaderThemeCustomChanges(for preset: ReaderTheme,
                                        _ change: (inout ReaderThemeCustom) -> Void) {
        // cannot guard here because we need nil to still execute; just use default init fallback
        var custom = self.readerThemeCustomChanges[preset.rawValue] ?? .init()

        // execute change closure (inout will ensure that `custom` is modified in-place)
        change(&custom)
        replaceReaderThemeCustomChanges(custom, for: preset)
    }

    /// Clear all user modifications from a given theme preset
    func resetReaderThemeCustomChanges(for preset: ReaderTheme) {
        self.readerThemeCustomChanges[preset.rawValue] = nil
    }

    /// Increase text size by 1 step
    func increaseTextSize() {
        modifyTextSize(by: 1)
    }

    /// Decrease text size by 1 step
    func decreaseTextSize() {
        modifyTextSize(by: -1)
    }

    /// Reset text size step to 0
    func resetTextSize() {
        self.readerTextSizeStep = 0
    }

    func applyUbiquitousChanges(forKeys keys: [String]) {
        guard syncAppearanceToICloud else { return }

        isApplyingUbiquitousChanges = true
        defer { isApplyingUbiquitousChanges = false }

        for key in keys {
            switch key {
            case Self.readerThemeKey:
                if let savedThemeString = ubiquitousStore?.object(forKey: Self.readerThemeKey) as? String,
                   let savedTheme = ReaderTheme.preset(withID: savedThemeString) {
                    self.readerTheme = savedTheme
                }
            case Self.readerThemeCustomChangesKey:
                if let savedThemeCustomChangesData = ubiquitousStore?.object(forKey: Self.readerThemeCustomChangesKey) as? Data,
                   let savedThemeCustomChanges = try? JSONDecoder().decode([String: ReaderThemeCustom].self,
                                                                           from: savedThemeCustomChangesData) {
                    self.readerThemeCustomChanges = savedThemeCustomChanges
                }
            case Self.readerTextSizeStepKey:
                if let readerTextSizeStep = ubiquitousStore?.object(forKey: Self.readerTextSizeStepKey) as? Int {
                    let readerTextSizeStepClamped = min( // clamp as a sanity check
                        max(readerTextSizeStep, ReaderThemeResolved.textSizeStepRange.lowerBound),
                        ReaderThemeResolved.textSizeStepRange.upperBound
                    )
                    self.readerTextSizeStep = readerTextSizeStepClamped
                }
            case Self.preferredColorSchemeKey:
                if let preferredColorSchemeString = ubiquitousStore?.object(forKey: Self.preferredColorSchemeKey) as? String,
                   let preferredColorScheme = PreferredColorScheme.scheme(withID: preferredColorSchemeString) {
                    self.preferredColorScheme = preferredColorScheme
                }
            default:
                break
            }
        }
    }

    // MARK: Functions (Private)

    private func modifyTextSize(by amount: Int) {
        let requestedSize = self.readerTextSizeStep + amount
        let cappedSize = min(
            max(requestedSize, ReaderThemeResolved.textSizeStepRange.lowerBound),
            ReaderThemeResolved.textSizeStepRange.upperBound
        )
        self.readerTextSizeStep = cappedSize
    }

    /// Helper used in didSet props
    private func writeToUbiquitousStore(_ value: Any, forKey key: String) {
        guard syncAppearanceToICloud, !isApplyingUbiquitousChanges else { return }
        ubiquitousStore?.set(value, forKey: key)
    }
}
