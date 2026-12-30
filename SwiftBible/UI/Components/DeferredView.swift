//
//  DeferredView.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-27.
//

import SwiftUI

/// Placeholder when it scrolls into view.. real content a moment later
///
/// - Library cards take longer than 8.3ms to build -- deferring specific subviews' rendering
/// splits work over 2-3 frames
/// - Only active for views inside ScrollView with .tracksScrolling()
/// - Placeholder must be same size as final view
struct DeferredView<Content: View, Placeholder: View>: View {

    // MARK: Properties

    let delay: Duration
    let content: () -> Content
    let placeholder: () -> Placeholder

    // MARK: Properties (Private)

    @Environment(\.scrollActivity) private var scrollActivity

    @State private var isContentVisible = false

    // MARK: Init

    init(delay: Duration,
         @ViewBuilder content: @escaping () -> Content,
         @ViewBuilder placeholder: @escaping () -> Placeholder) {
        self.delay = delay
        self.content = content
        self.placeholder = placeholder
    }

    // MARK: Views

    var body: some View {
        // dont use group; Group modifiers move to whichever child is showing
        // (would restart task every swap)
        ZStack {
            if isContentVisible || scrollActivity?.isScrolling != true {
                content()
            } else {
                placeholder()
            }
        }
        .task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            isContentVisible = true
        }
        // LazyVStack keeps @State of card after it scrolls away; start over next time
        .onDisappear {
            isContentVisible = false
        }
    }
}

/// Is the surrounding ScrollView moving?
///
/// NOT @Observable bc DeferredView only reads it when it appears
/// Observing would update all cards every time scrolling starts/stops
final class ScrollActivity {
    var isScrolling = false
}

extension EnvironmentValues {
    /// Set by .tracksScrolling()
    @Entry var scrollActivity: ScrollActivity?
}

extension View {
    /// Lets DeferredViews inside this ScrollView wait only while it's moving
    func tracksScrolling() -> some View {
        modifier(ScrollActivityModifier())
    }
}

private struct ScrollActivityModifier: ViewModifier {

    @State private var scrollActivity = ScrollActivity()

    func body(content: Content) -> some View {
        content
            .onScrollPhaseChange { _, newPhase in
                scrollActivity.isScrolling = newPhase.isScrolling
            }
            .environment(\.scrollActivity, scrollActivity)
    }
}
