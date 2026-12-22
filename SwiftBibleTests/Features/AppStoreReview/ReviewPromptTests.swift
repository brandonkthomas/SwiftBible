//
//  ReviewPromptTests.swift
//  SwiftBibleTests
//

import Foundation
import Testing
@testable import SwiftBible

/// ReviewPrompt decides when to show the system Rate App dialog:
/// after 5 launches or 2 hours of use, and only once
@MainActor
struct ReviewPromptTests {

    // MARK: Step 1: isDue

    /// 4 launches and 1 second short of 2 hours is not enough
    @Test func notDueBeforeEitherThreshold() {
        let prompt = ReviewPrompt(launchCount: 4, activeTime: 2 * 60 * 60 - 1, hasPrompted: false)
        #expect(!prompt.isDue)
    }

    /// Either threshold alone is enough
    @Test func dueAtEitherThreshold() {
        let byLaunches = ReviewPrompt(launchCount: 5, activeTime: 0, hasPrompted: false)
        let byTime = ReviewPrompt(launchCount: 1, activeTime: 2 * 60 * 60, hasPrompted: false)
        #expect(byLaunches.isDue)
        #expect(byTime.isDue)
    }

    /// Once the dialog has been requested, it is never due again
    @Test func notDueAfterPrompting() {
        let prompt = ReviewPrompt(launchCount: 50, activeTime: 10 * 60 * 60, hasPrompted: true)
        #expect(!prompt.isDue)
    }

    // MARK: Step 2: load + save

    /// A fresh, empty UserDefaults for each test, so tests never touch the app's real values
    private func makeDefaults() -> UserDefaults {
        let suiteName = "ReviewPromptTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defaults.removePersistentDomain(forName: suiteName)
        return defaults
    }

    /// A new install has no saved values, so everything starts at zero
    @Test func loadFromEmptyDefaultsStartsAtZero() {
        let prompt = ReviewPrompt.load(from: makeDefaults())
        #expect(prompt == ReviewPrompt(launchCount: 0, activeTime: 0, hasPrompted: false))
    }

    /// Saved values come back unchanged
    @Test func savedValuesLoadBack() {
        let defaults = makeDefaults()
        let saved = ReviewPrompt(launchCount: 3, activeTime: 1800, hasPrompted: true)
        saved.save(to: defaults)
        #expect(ReviewPrompt.load(from: defaults) == saved)
    }

    // MARK: Step 3: recordLaunch + addActiveTime

    /// Each launch adds exactly 1
    @Test func recordLaunchAddsOne() {
        var prompt = ReviewPrompt(launchCount: 4, activeTime: 0, hasPrompted: false)
        prompt.recordLaunch()
        #expect(prompt.launchCount == 5)
    }

    /// The time between becoming active and leaving is added to the total
    @Test func addActiveTimeAddsTheElapsedSeconds() {
        var prompt = ReviewPrompt(launchCount: 1, activeTime: 600, hasPrompted: false)
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        prompt.addActiveTime(from: start, to: start.addingTimeInterval(90))
        #expect(prompt.activeTime == 690)
    }

    /// If the clock moved backwards (user changed the time), nothing is subtracted
    @Test func addActiveTimeIgnoresNegativeIntervals() {
        var prompt = ReviewPrompt(launchCount: 1, activeTime: 600, hasPrompted: false)
        let start = Date(timeIntervalSinceReferenceDate: 1_000)
        prompt.addActiveTime(from: start, to: start.addingTimeInterval(-90))
        #expect(prompt.activeTime == 600)
    }

    // MARK: Step 5a: shouldRequest

    /// Launch is the one moment the dialog may appear over the Read tab
    @Test func requestsAtLaunchEvenOnReadTab() {
        let prompt = ReviewPrompt(launchCount: 5, activeTime: 0, hasPrompted: false)
        #expect(prompt.shouldRequest(atLaunch: true, onReadTab: true))
    }

    /// After launch, a due prompt waits until another tab is showing
    @Test func afterLaunchWaitsForAnotherTab() {
        let prompt = ReviewPrompt(launchCount: 5, activeTime: 0, hasPrompted: false)
        #expect(!prompt.shouldRequest(atLaunch: false, onReadTab: true))
        #expect(prompt.shouldRequest(atLaunch: false, onReadTab: false))
    }

    /// Nothing is requested unless the prompt is due
    @Test func neverRequestsWhenNotDue() {
        let notYet = ReviewPrompt(launchCount: 4, activeTime: 0, hasPrompted: false)
        let alreadyAsked = ReviewPrompt(launchCount: 9, activeTime: 0, hasPrompted: true)
        #expect(!notYet.shouldRequest(atLaunch: true, onReadTab: false))
        #expect(!alreadyAsked.shouldRequest(atLaunch: true, onReadTab: false))
    }

    // MARK: Step 5c: off during test runs

    /// This test runs inside the app process, so counting, timing, and the dialog are all off
    @Test func disabledWhileHostedByTests() {
        #expect(!AppEnvironment.isReviewPromptEnabled)
    }
}
