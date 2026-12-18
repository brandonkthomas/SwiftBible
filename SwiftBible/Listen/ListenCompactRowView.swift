//
//  ListenCompactRowView.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-17.
//

import SwiftUI

/// Listen Mode's collapsed platter row: passage, time left, play/pause
struct ListenCompactRowView: View {

    // MARK: Properties (Private, Environment)

    /// What's our current configured theme?
    @Environment(\.readerTheme) private var readerTheme

    // MARK: Properties (Private, Dynamic Type)

    // Row height is fixed, so these stop growing at the largest standard size
    private static let titleFontBaseSize: CGFloat = 14
    private static let stateFontBaseSize: CGFloat = 12

    @ScaledMetric(relativeTo: .body) private var scaledTitleFontSize = Self.titleFontBaseSize
    @ScaledMetric(relativeTo: .body) private var scaledStateFontSize = Self.stateFontBaseSize

    // MARK: Views

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                ListenPassageTitleView()
                    .font(readerTheme.font(fixedSize: ScaledMetricLimit.capped(scaledTitleFontSize,
                                                                               base: Self.titleFontBaseSize),
                                           weight: .medium))
                ListenTimeLeftView()
                    .font(readerTheme.font(fixedSize: ScaledMetricLimit.capped(scaledStateFontSize,
                                                                               base: Self.stateFontBaseSize),
                                           weight: .regular))
                    .foregroundStyle(.secondary)
            }
            .padding(.leading, 6)

            Spacer(minLength: 0)

            ListenPlayButton(diameter: 44, symbolSize: 18)
        }
    }
}

/// "Genesis 1", for the chapter that's open in the Reader
struct ListenPassageTitleView: View {

    /// Read appEnvironment.readerStore environment value from current view environment
    @Environment(ReaderStore.self) private var readerStore: ReaderStore

    var body: some View {
        if let selectedBook = readerStore.selectedBook {
            Text(verbatim: "\(selectedBook.displayName) \(readerStore.selectedChapter?.displayName ?? "")")
                .lineLimit(1)
        }
    }
}

/// "~2 min remaining", or "Not Playing"
struct ListenTimeLeftView: View {

    /// Read appEnvironment.listenStore environment value from current view environment
    @Environment(ListenStore.self) private var listenStore: ListenStore

    var body: some View {
        if case .downloading = listenStore.state {
            Text("Downloading voices...")
                .lineLimit(1)
        } else if let secondsLeft = listenStore.secondsLeft {
            // Round up to whole minutes, minimum 1 (e.g. "~2 min")
            // Preferred as the calculation is very inaccurate/jumps around
            let minutesLeft = max(1, Int((secondsLeft / 60).rounded(.up)))
            Text("~\(minutesLeft) min remaining")
                .monospacedDigit()
                .lineLimit(1)
        } else {
            Text("Not Playing")
                .lineLimit(1)
        }
    }
}

// MARK: Previews

#Preview {
    ListenCompactRowView()
        .frame(height: 44)
        .padding()
        .previewEnvironment()
}
