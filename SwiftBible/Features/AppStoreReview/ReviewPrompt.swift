//
//  ReviewPrompt.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-21.
//

import Foundation

struct ReviewPrompt: Equatable {

    // MARK: Properties (Static)

    static let requiredLaunchCount: Int = 5
    static let requiredActiveTime: TimeInterval = (TimeInterval.hour * 2)

    private static let launchCountKey = "net.brandonthomas.SwiftBible.reviewPromptLaunchCount"
    private static let activeTimeKey = "net.brandonthomas.SwiftBible.reviewPromptActiveTime"
    private static let hasPromptedKey = "net.brandonthomas.SwiftBible.reviewPromptHasPrompted"

    /// How many times has the app launched, TOTAL, for this install?
    var launchCount: Int

    /// How much time has been spent in-app, TOTAL, for this install?
    var activeTime: TimeInterval

    /// Have we asked for a review yet?
    var hasPrompted: Bool

    // MARK: Properties (Computed)

    /// Are we ready to ask for a review yet?
    ///
    /// true if we've launched the app 5 times OR we've used the app for 2 hours
    var isDue: Bool {
        !hasPrompted
            && (launchCount >= Self.requiredLaunchCount
                || activeTime >= Self.requiredActiveTime)
    }

    // MARK: Properties (Private)

    // MARK: Functions

    /// Load our analytics
    static func load(from defaults: UserDefaults) -> ReviewPrompt {
        let launchCount = defaults.integer(forKey: Self.launchCountKey)
        let activeTime = defaults.double(forKey: Self.activeTimeKey)  // TimeInterval is a Double
        let hasPrompted = defaults.bool(forKey: Self.hasPromptedKey)

        return ReviewPrompt(
            launchCount: launchCount,
            activeTime: activeTime,
            hasPrompted: hasPrompted
        )
    }

    /// Persist our analytics
    func save(to defaults: UserDefaults) {
        defaults.set(launchCount, forKey: Self.launchCountKey)
        defaults.set(activeTime, forKey: Self.activeTimeKey)
        defaults.set(hasPrompted, forKey: Self.hasPromptedKey)
    }

    /// Is this instant a good time to show the dialog?
    func shouldRequest(atLaunch: Bool, onReadTab: Bool) -> Bool {
        // make sure we've already met the launch/time criteria
        guard isDue else { return false }

        if atLaunch && onReadTab {
            // at launch, we can quickly show then get out of the way
            return true
        } else if !atLaunch && onReadTab {
            // after launch, this dialog should NEVER interrupt users' reading
            return false
        } else if !atLaunch && !onReadTab {
            // another tab is showing
            return true
        } else if atLaunch && !onReadTab {
            // another tab is showing at launch
            // can only happen via springboard context menu shortcuts
            return true
        } else {
            // no other cases exist; sanity check
            return false
        }
    }

    /// Save a launch
    mutating func recordLaunch() {
        launchCount += 1
    }

    /// Add time that we've been active in-app
    mutating func addActiveTime(from start: Date, to end: Date) {
        // find total elapsed time
        let elapsedTime = end.timeIntervalSince(start)
        // discard invalid parameters
        guard elapsedTime.sign == .plus else { return }
        // add to self
        self.activeTime += elapsedTime
    }
}
