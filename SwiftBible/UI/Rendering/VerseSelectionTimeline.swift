//
//  VerseSelectionTimeline.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-22.
//

import SwiftUI

/// Supplies running time (seconds) that VerseHighlightRenderer's selection shader needs
///
/// Time is nil (= outline holds still, no redraws) while inactive or when Reduce Motion is on
struct VerseSelectionTimeline<Content: View>: View {

    // MARK: Properties

    /// Is there a selection to animate?
    let isActive: Bool

    @ViewBuilder let content: (Float?) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Shader floats lose precision with large values, so count from here instead of a fixed date
    @State private var startDate: Date = .now

    /// Pulse moves slowly so 20 fps is enough (reveal/fade animations still run at full rate)
    private static var frameInterval: TimeInterval { 1 / 20 }

    // MARK: Views

    var body: some View {
        let isAnimating = isActive && !reduceMotion

        TimelineView(.animation(minimumInterval: Self.frameInterval, paused: !isAnimating)) { context in
            content(isAnimating
                    ? Float(context.date.timeIntervalSince(startDate))
                    : nil)
        }
    }
}
