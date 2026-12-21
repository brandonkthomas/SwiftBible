//
//  SwatchRow.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-20.
//

import SwiftUI

/// Horizontally scrolling row of color swatches; the centered swatch is the selection
struct SwatchRow<Item: Hashable>: View {

    /// Items to show, in order
    let items: [Item]
    ///
    @Binding var selection: Item
    /// Fill color for an item's swatch
    let color: (Item) -> Color
    ///
    var swatchSize: CGFloat = 54
    ///
    var ringSize: CGFloat = 60

    /// Centered item; nil until the user scrolls or taps
    @State private var centeredID: Item?

    /// Triggered when selection is changed
    @State private var hapticTrigger: Bool = false

    /// Opening scroll position: 0 centers the first swatch, 1 centers the last
    private var initialAnchor: UnitPoint {
        let index = items.firstIndex(of: selection) ?? 0
        let lastIndex = max(items.count - 1, 1)
        return UnitPoint(x: CGFloat(index) / CGFloat(lastIndex), y: 0.5)
    }

    ///
    var body: some View {
        ZStack {
            // 1) Scrolling row
            // GeometryReader gives the row width on the first layout, so the margins exist before the first scroll
            GeometryReader { proxy in
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(items, id: \.self) { item in
                            Circle()
                                .fill(color(item))
                                .frame(width: swatchSize, height: swatchSize)
                                // always show light colors here
                                .environment(\.colorScheme, .light)
                                // allow tapping circles to change selection
                                .onTapGesture {
                                    withAnimation { centeredID = item }
                                }
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                // keep moving the scrollview until a child lines up w/ left edge of content
                .scrollTargetBehavior(.viewAligned)
                // move left edge to middle
                .contentMargins(.horizontal,
                                (proxy.size.width - swatchSize) / 2,
                                for: .scrollContent)
                // center selection on first paint (setting centeredID in onAppear lands on the wrong swatch during the push animation)
                .defaultScrollAnchor(initialAnchor, for: .initialOffset)
                // find who is in the middle & move there
                .scrollPosition(id: $centeredID, anchor: .center)
                // track selected ID (skip nil)
                .onChange(of: centeredID) { _, newValue in
                    // make sure we have a value to set
                    guard let newValue, newValue != selection else { return }
                    // save new value
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selection = newValue
                    }
                    // trigger haptic
                    hapticTrigger.toggle()
                }
                // haptic on selection change
                .sensoryFeedback(.selection,
                                 trigger: hapticTrigger)
            }
            // height
            .frame(height: swatchSize)

            // 2) Clear glass indicator
            Color.clear
                .frame(width: ringSize, height: ringSize)
                .glassEffect(.clear, in: .circle)
                .allowsHitTesting(false)
        }
    }
}

#Preview {
    @Previewable @State var background: AppIconBackground = .heather
    @Previewable @State var bible: AppIconBible = .brown
    VStack(spacing: 12) {
        SwatchRow(items: AppIconBackground.allCases,
                  selection: $background,
                  color: \.color)
        Text(background.displayName)
    }
    VStack(spacing: 12) {
        SwatchRow(items: AppIconBible.allCases,
                  selection: $bible,
                  color: \.color)
        Text(bible.displayName)
    }
}
