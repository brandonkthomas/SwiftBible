//
//  AppIconPreview.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-20.
//

import SwiftUI

/// Preview for a given AppIconChoice
struct AppIconPreview: View {

    // MARK: Properties

    /// Which icon set do we need to present?
    var choice: AppIconChoice

    /// Which appearance do we need to present?
    var appearance: ColorScheme

    ///
    var size: CGFloat = 120

    /// Do we need to render glassEffect?
    var usesGlassEffect: Bool = true

    // MARK: Properties (Private, Computed)

    /// Dark = base w/ 6% white + base;
    /// Light = base w/ 10% white + base w/ 3% black
    private var colorSetForGradient: [Color] {
        appearance == .dark
        // dark gradient
        ? [Color(red: 0.125, green: 0.122, blue: 0.125), // #201f20
           choice.background.color]
        // light gradient
        : [choice.background.color.mix(with: .white, by: 0.10),
           choice.background.color.mix(with: .black, by: 0.03)]
    }

    // MARK: Properties (Private)

    ///
    private let bibleScale: CGFloat = 0.75

    ///
    @Environment(\.colorScheme) private var colorScheme

    // MARK: Views

    ///
    var body: some View {
        ZStack {
            LinearGradient(colors: colorSetForGradient,
                           startPoint: .top,
                           endPoint: .bottom)
            Image(choice.bible.image)
                .resizable()
                .scaledToFit()
                .frame(width: size * bibleScale, height: size * bibleScale)
                .shadow(color: .black.opacity(0.5), radius: 2)
        }
        .frame(width: size, height: size)
        .clipShape(AppIconShape())
        .glassEffect(usesGlassEffect ? .clear : .identity, in: AppIconShape())
        // Locks asset colors/images to this appearance, regardless of system setting
        .environment(\.colorScheme, appearance)
    }
}

/// Home Screen app icon (22.37% corner ratio)
struct AppIconShape: Shape {
    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let square = CGRect(x: rect.midX - side / 2,
                            y: rect.midY - side / 2,
                            width: side,
                            height: side)
        return RoundedRectangle(cornerRadius: side * 0.2237,
                                style: .continuous)
        .path(in: square)
    }
}

#Preview("All Icons") {
    @Previewable @State var colorScheme: ColorScheme = .light

    VStack(spacing: 24) {
        HStack {
            AppIconPreview(choice: .init(background: .parchment,
                                         bible: .brown),
                           appearance: colorScheme)
            AppIconPreview(choice: .init(background: .clay,
                                         bible: .navy),
                           appearance: colorScheme)
            AppIconPreview(choice: .init(background: .sky,
                                         bible: .black),
                           appearance: colorScheme)
        }
        HStack {
            AppIconPreview(choice: .init(background: .ash,
                                         bible: .navy),
                           appearance: colorScheme)
            AppIconPreview(choice: .init(background: .blush,
                                         bible: .black),
                           appearance: colorScheme)
            AppIconPreview(choice: .init(background: .heather,
                                         bible: .brown),
                           appearance: colorScheme)
        }
        HStack {
            AppIconPreview(choice: .init(background: .olive,
                                         bible: .black),
                           appearance: colorScheme)
            AppIconPreview(choice: .init(background: .wheat,
                                         bible: .brown),
                           appearance: colorScheme)
        }
        Button {
            withAnimation(.easeInOut(duration: 0.4)) {
                colorScheme = colorScheme == .light ? .dark : .light
            }
        } label: {
            Label(colorScheme == .light ? "Dark" : "Light",
                  systemImage: colorScheme == .light ? "moon.fill" : "sun.max.fill")
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.bordered)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color(.systemBackground))
    .environment(\.colorScheme, colorScheme)
}
