//
//  HighlightPickerView.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-09-27.
//

import SwiftUI

/// Highlight action item for an annotation
struct HighlightPickerView: View {

    // MARK: Closures

    /// What should we do when we need to save this as a new highlight annotation?
    let onCreateRequested: (VerseAnnotationHighlightColor) -> Void

    /// What should we do when we need to delete this highlight annotation?
    let onDeleteRequested: () -> Void

    // MARK: Properties

    let existingHighlightColors: [VerseAnnotationHighlightColor]?

    // MARK: Properties (Private)

    /// Triggered when we need to dismiss this view
    @Environment(\.dismiss) private var dismiss

    /// Triggered when a highlight popover button is tapped
    @State private var highlightHapticTrigger: Bool = false

    /// Color button diameter; scales with Dynamic Type
    @ScaledMetric(relativeTo: .body) private var buttonSize: CGFloat = 30

    // MARK: Views

    var body: some View {
        GlassEffectContainer(spacing: 15) {
            HStack(spacing: 15) {
                // show 1 button for each public color
                ForEach(VerseAnnotationHighlightColor.allCases, id: \.rawValue) { item in
                    highlightColorButton(for: item)
                }
            }
            // popover padding on L/R
            .padding(EdgeInsets(top: 0, leading: 10, bottom: 0, trailing: 10))
            // open minimal popover view
            .presentationCompactAdaptation(.none)
        }
    }

    /// Produces a selectable circle button for a given highlight color
    private func highlightColorButton(for color: VerseAnnotationHighlightColor) -> some View {
        let selected = existingHighlightColors?.contains(color) ?? false
        let colorName = color.rawValue.capitalized

        return Button(action: {
            withAnimation(.snappy(duration: 0.35)) {
                if selected { onDeleteRequested() } else { onCreateRequested(color) }
            }
            highlightHapticTrigger.toggle()
            dismiss()
        }) {
            Group {
                if selected {
                    // color the symbol only: a foreground style on the framed label turns off
                    // the interactive glass press effect (iOS 26.3 + 27.2)
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.primary)
                } else {
                    Text(verbatim: "")
                }
            }
            .frame(width: buttonSize, height: buttonSize)
        }
        // on the Button: its visible content is only a checkmark or empty text
        .accessibilityLabel(selected
                            ? Text("Remove \(colorName) Highlight")
                            : Text("Add \(colorName) Highlight"))
        // blend in w/ surrounding elements; interactive; tint to correct color
        .glassEffect(.regular.tint(color.uiColor).interactive(),in: .circle)
        // haptic on selection; warning when removing an existing highlight
        .sensoryFeedback(selected ? .warning : .success, trigger: highlightHapticTrigger)
    }
}

#Preview {
    @Previewable @State var isHighlightPopoverPresented: Bool = false

    Button(action: {
        isHighlightPopoverPresented = true
    }) {
        Image(systemName: "pencil")
            .glassEffect(.regular, in: .circle)
            .imageScale(.large)
            .scaleEffect(3)
            .symbolRenderingMode(.palette)
            .foregroundStyle(.primary, .gray)
        // allow transition between image states
            .contentTransition(.symbolEffect(.replace.offUp.byLayer, options: .nonRepeating))
    }
    .popover(isPresented: $isHighlightPopoverPresented,
             attachmentAnchor: .point(.top),
             arrowEdge: .bottom,
             content: {
        HighlightPickerView(onCreateRequested: { color in },
                            onDeleteRequested: {},
                            existingHighlightColors: [.blue,.green])
    })
}
