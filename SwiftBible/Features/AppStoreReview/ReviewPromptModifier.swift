//
//  ReviewPromptModifier.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-21.
//

import StoreKit
import SwiftUI

struct ReviewPromptModifier: ViewModifier {

    /// Are we on the Read tab?
    let isReading: Bool

    /// Is SwiftBible foregrounded?
    @Environment(\.scenePhase) private var scenePhase

    /// Request Review action
    @Environment(\.requestReview) private var requestReview

    @State private var activeStartDate: Date?
    @State private var hasLaunched: Bool = false

    func body(content: Content) -> some View {
        content
            // Track Elapsed Usage Time
            // Change watcher for when we become active
            .onChange(of: scenePhase, initial: true) { oldValue, newValue in
                guard AppEnvironment.isReviewPromptEnabled else { return }

                let defaults = UserDefaults.standard

                if oldValue != .active, newValue == .active {
                    // we are now active
                    self.activeStartDate = Date.now
                    // derive atLaunch BEFORE flipping hasLaunched, otherwise it's never true
                    let atLaunch = !hasLaunched
                    self.hasLaunched = true
                    showReviewPromptIfNeeded(atLaunch: atLaunch)
                } else if let activeStartDate, oldValue == .active && newValue != .active {
                    // we are now inactive/backgrounded; save & reset local tracking
                    var reviewPrompt = ReviewPrompt.load(from: defaults)
                    reviewPrompt.addActiveTime(from: activeStartDate, to: Date.now)
                    reviewPrompt.save(to: defaults)

                    self.activeStartDate = nil
                }
            }
            // Change watcher for Tab switch
            .onChange(of: isReading) { oldValue, newValue in
                guard AppEnvironment.isReviewPromptEnabled else { return }

                // only if we moved off of Read tab
                if oldValue == true, newValue == false {
                    showReviewPromptIfNeeded(atLaunch: false)
                }
            }
    }

    private func showReviewPromptIfNeeded(atLaunch: Bool) {
        guard AppEnvironment.isReviewPromptEnabled else { return }

        let defaults = UserDefaults.standard
        var reviewPrompt = ReviewPrompt.load(from: defaults)
        let shouldRequest = reviewPrompt.shouldRequest(atLaunch: atLaunch,
                                                       onReadTab: isReading)
        if shouldRequest, scenePhase == .active {
            requestReview()
            reviewPrompt.hasPrompted = true
            reviewPrompt.save(to: defaults)
        }
    }
}
