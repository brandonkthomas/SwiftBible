//
//  AppEnvironment.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 6/27/26.
//

import Foundation
import Observation
import OSLog
import TipKit
import SwiftData // for PersistentModel/ModelContainer/ModelConfiguration/Schema

/// App-wide owner of various repositories (AppConfiguration, ReaderStore, LibraryRepository)
///
/// This is our composition root:
/// - SwiftBibleApp creates one AppEnvironment()
/// - AppEnvironment creates/reads AppConfiguration
/// - AppEnvironment uses that config to choose/create repositories
/// - SwiftBibleApp injects only the view-facing objects
@Observable
final class AppEnvironment {

    // MARK: Properties

    let readerStore: ReaderStore
    let listenStore: ListenStore
    let passageStore: BiblePassageStore
    let catalogStore: BibleCatalogStore
    let libraryStore: LibraryStore
    let searchStore: SearchStore
    let preferencesStore: PreferencesStore

    let networkMonitor: NetworkMonitor

    let appConfiguration: AppConfiguration

    /// SwiftBible: Store the protocol itself for dependency inversion
    let libraryRepository: LibraryRepository
    
    /// System: Manages app-wide model storage
    let modelContainer: ModelContainer

    private static let logger = Logger(subsystem: "SwiftBible", category: "AppEnvironment")

    /// True when the app process is hosting a test bundle (XCTest or Swift Testing).
    /// Xcode sets XCTestConfigurationFilePath for hosted runs; the class check covers runners that don't.
    private static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        || NSClassFromString("XCTestCase") != nil
    }

    /// True when launched with `-seedLibraryInMemory` (DEBUG builds only)
    /// Library will use in-memorystore seeded from `LibrarySeedFixtures`... on-disk store and iCloud are ignored
    private static var isSeedingLibrary: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-seedLibraryInMemory")
        #else
        false
        #endif
    }

    /// True when launched with `-uiTestFixtures` (DEBUG builds only; set by `ReaderRegressionUITests`)
    /// Bible content, caches, library, and preferences come from `UITestFixtures` and in-memory stores:
    /// no YouVersion/Crossway/AO Lab requests, no iCloud, no tips
    private static var isUsingUITestFixtures: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-uiTestFixtures")
        #else
        false
        #endif
    }

    /// True when launched with `-marketingScreenshots` (DEBUG builds only; set by `MarketingScreenshotTests`)
    /// Library and preferences come from `LibrarySeedFixtures` and `MarketingScreenshotFixtures`:
    /// no iCloud, no tips
    private static var isCapturingMarketingScreenshots: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-marketingScreenshots")
        #else
        false
        #endif
    }

    /// True when launched with `-reviewPromptDisabled` (DEBUG builds only)
    private static var reviewPromptDisabledFlagExists: Bool {
#if DEBUG
        ProcessInfo.processInfo.arguments.contains("-uiTestFixtures")
#else
        false
#endif
    }

    /// Should we enable the App Store Review Prompt timer/tracking/etc?
    static var isReviewPromptEnabled: Bool {
        !reviewPromptDisabledFlagExists && !isRunningTests && !isUsingUITestFixtures
        && !isCapturingMarketingScreenshots
    }

    /// Library store is in memory (seeded) rather than on disk
    private static var usesInMemoryLibrary: Bool {
        isSeedingLibrary || isUsingUITestFixtures || isCapturingMarketingScreenshots
    }

    /// Fresh, empty preferences per UI test launch, so the Reader always opens Genesis 1
    /// (or the passage set by `MarketingScreenshotFixtures`)
    private static func makeUserDefaults() -> UserDefaults {
        let suiteName = "SwiftBible.uiTestFixtures"
        guard isUsingUITestFixtures || isCapturingMarketingScreenshots,
              let fixtureDefaults = UserDefaults(suiteName: suiteName) else {
            return .standard
        }
        fixtureDefaults.removePersistentDomain(forName: suiteName)
        return fixtureDefaults
    }

    // MARK: Init

    // Failable init is not desirable here;
    // if we fail, we need to pass along *why* so that we can show the reason in UI.
    // For now, NOT using "throws"... TODO: convert SwiftBibleApp to proper throwing interceptor
    init() {
        // AppConfiguration - API keys
        let appConfiguration = AppConfiguration()
        self.appConfiguration = appConfiguration

        // deps (set to self @ bottom of init)
        let prefStore = PreferencesStore(userDefaults: Self.makeUserDefaults(),
                                         ubiquitousStore: Self.isRunningTests
                                         || Self.isUsingUITestFixtures
                                         || Self.isCapturingMarketingScreenshots
                                         ? nil
                                         : NSUbiquitousKeyValueStore.default)
        #if DEBUG
        if Self.isCapturingMarketingScreenshots {
            MarketingScreenshotFixtures.apply(to: prefStore)
        }
        #endif

        // ModelContainer - app-wide @Model storage
        do {
            // Only enable iCloud when NOT running tests & our Preference is enabled
            // Hosted test runs launch the app too; keep them off iCloud so they never sync the real store
            let cloudKitDB: ModelConfiguration.CloudKitDatabase =
                !Self.isRunningTests && prefStore.syncAnnotationsToICloud
                ? .private("iCloud.net.brandonthomas.SwiftBible")
                : .none
            let modelConfiguration = Self.usesInMemoryLibrary
                ? ModelConfiguration(isStoredInMemoryOnly: true,
                                     cloudKitDatabase: .none)
                : ModelConfiguration(url: AppDirectories.libraryStore,
                                     cloudKitDatabase: cloudKitDB)

            // Perform best-effort backup (if needed) BEFORE we assign modelContainer
            do {
                if let currentBuildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String,
                   !Self.isRunningTests,
                   !Self.usesInMemoryLibrary {
                    let backupURL = AppDirectories.libraryStoreBackups

                    let backup = LibraryStoreBackup(storeURL: modelConfiguration.url,
                                                    backupsDirectory: backupURL,
                                                    userDefaults: UserDefaults.standard)

                    _ = try backup.backUpIfBuildChanged(currentBuildNumber: currentBuildNumber)
                }
            } catch {
                // the store still opens; only this build's pre-migration copy is missing
                Self.logger.error("LibraryStoreBackup failed; continuing without a backup: \(error.localizedDescription)")
            }

            // We're done here...
            self.modelContainer = try ModelContainer.library(configuration: modelConfiguration)
        } catch {
            preconditionFailure("Failed to initialize ModelContainer: \(error.localizedDescription)")
        }

        // LibraryRepository - storage for annotations
        let libraryRepository = SwiftDataLibraryRepository(modelContainer: modelContainer)

        #if DEBUG
        if Self.usesInMemoryLibrary {
            let seedAnnotations = Self.isUsingUITestFixtures
                ? UITestFixtures.annotations
                : Self.isCapturingMarketingScreenshots
                    ? MarketingScreenshotFixtures.annotations
                    : LibrarySeedFixtures.annotations
            do {
                try libraryRepository.seed(seedAnnotations)
            } catch {
                Self.logger.error("Seeding library from LibrarySeedFixtures failed: \(error.localizedDescription)")
            }
        }
        #endif

        do {
            // Try to merge dupes first (iCloud race/edge case)
            try libraryRepository.mergeDuplicateTags()
        } catch {
            Self.logger.error("libraryRepository.mergeDuplicateTags() failed: \(error.localizedDescription)")
        }

        self.libraryRepository = libraryRepository

        // ReaderStore [pre-req] - API requests, Reader state, etc
        guard let apiKey = appConfiguration.youVersionApiKey else {
            preconditionFailure("Missing YOUVERSION_APP_KEY in bundled Secrets.plist")
        }

        // deps
        let youVersionRepository = YouVersionBibleRepository(apiKey: apiKey,
                                                             baseURL: appConfiguration.youVersionBaseURL,
                                                             urlSession: .shared)
        // NLT (Tyndale) was removed 2026-11-20 as Tyndale ended public API access on 2027-01-01
        // Picker now lists it as unavailable (DisabledTranslation)
        var routes: [RoutingBibleRepository.Route] = []

        // AO Lab serves KJV; no key needed
        let aoLabRepository = AOLabBibleRepository(baseURL: appConfiguration.aoLabBaseURL,
                                                   urlSession: .shared)
        routes.append(.init(translationIDs: [AOLabBibleRepository.kjvTranslation.id],
                            repository: aoLabRepository))

        // Crossway serves the ESV; without its key that ID stays with YouVersion
        if let crosswayApiKey = appConfiguration.crosswayApiKey {
            let crosswayRepository = CrosswayBibleRepository(apiKey: crosswayApiKey,
                                                             baseURL: appConfiguration.crosswayBaseURL,
                                                             urlSession: .shared)
            routes.append(.init(translationIDs: [CrosswayBibleRepository.esvTranslation.id],
                                repository: crosswayRepository))
        } else {
            Self.logger.error("Missing CROSSWAY_APP_KEY in bundled Secrets.plist; ESV routing disabled")
        }

        var bibleRepository: any BibleRepository = RoutingBibleRepository(fallbackRepository: youVersionRepository,
                                                                          routes: routes)
        #if DEBUG
        if Self.isUsingUITestFixtures {
            bibleRepository = FakeBibleRepository(books: UITestFixtures.books,
                                                  passages: UITestFixtures.passages)
        }
        #endif

        // BiblePassageStore (+ DiskPassageCache)
        // UI test fixtures skip the disk caches, which hold real translations and passages
        var passageCache: any PassageCache = InMemoryPassageCache()
        if !Self.isUsingUITestFixtures {
            do {
                passageCache = try DiskPassageCache()
            } catch {
                Self.logger.error("Failed to initialize DiskPassageCache: \(error.localizedDescription)")
            }
        }

        // NetworkMonitor - live connection status (online only passages, reload on reconnect)
        let networkMonitor = NetworkMonitor()
        networkMonitor.start()
        self.networkMonitor = networkMonitor

        // UI test fixtures never go offline: the fake repository needs no connection
        let networkStatus: any NetworkStatusProviding = Self.isUsingUITestFixtures
            ? AlwaysOnlineNetworkStatus()
            : networkMonitor

        self.passageStore = BiblePassageStore(repository: bibleRepository,
                                              passageCache: passageCache,
                                              networkStatus: networkStatus)

        // BibleCatalogStore (+ DiskCatalogCache)
        var catalogCache: any CatalogCache = InMemoryCatalogCache()
        if !Self.isUsingUITestFixtures {
            do {
                catalogCache = try DiskCatalogCache()
            } catch {
                Self.logger.error("Failed to initialize DiskCatalogCache: \(error.localizedDescription)")
            }
        }

        self.catalogStore = BibleCatalogStore(repository: bibleRepository,
                                              catalogCache: catalogCache)

        // PreferencesStore
        self.preferencesStore = prefStore

        // ReaderStore 2 - API requests, Reader state, etc
        self.readerStore = ReaderStore(passageStore: passageStore,
                                       catalogStore: catalogStore,
                                       preferencesStore: preferencesStore,
                                       libraryRepository: libraryRepository)

        // ListenStore
        self.listenStore = ListenStore(model: PhononListenModel(),
                                       networkStatus: networkStatus,
                                       output: ListenAudioOutput())

        // LibraryStore 2 - presentation view for annotations
        self.libraryStore = LibraryStore(libraryRepository: libraryRepository,
                                         catalogStore: catalogStore,
                                         passageStore: passageStore)

        // SearchStore
        self.searchStore = SearchStore(repository: bibleRepository,
                                       libraryStore: libraryStore,
                                       bibleCatalogStore: catalogStore,
                                       biblePassageStore: passageStore)

        // Done with deps...
        // TipKit
        if !Self.isRunningTests {
            do {
                // Show every tip again: Xcode runs only (the shared scheme passes -resetTips;
                // archived/TestFlight builds never get scheme arguments)
                if ProcessInfo.processInfo.arguments.contains("-resetTips") {
                    try Tips.resetDatastore()
                }
                // Tip popovers would cover the controls UI tests tap
                if Self.isUsingUITestFixtures || Self.isCapturingMarketingScreenshots {
                    Tips.hideAllTipsForTesting()
                }
                try Tips.configure()
            } catch {
                Self.logger.error("Failed to initialize TipKit: \(error.localizedDescription)")
            }
        }

        // ReviewPrompt
        if Self.isReviewPromptEnabled {
            var reviewPrompt = ReviewPrompt.load(from: UserDefaults.standard)
            reviewPrompt.recordLaunch()
            reviewPrompt.save(to: UserDefaults.standard)
        }
    }
}
