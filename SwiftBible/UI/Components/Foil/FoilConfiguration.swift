//
//  FoilConfiguration.swift
//  SwiftFoil
//
//  Created by Brandon Thomas on 2026-12-11.
//

import SwiftUI

/// Tunable values for `FoilCard`. Presets are starting points; the demo's
/// tuning panel edits a copy so values can be dialed in on device
struct FoilConfiguration {

    // MARK: Shape

    var cornerRadius: CGFloat = 20

    /// White die-cut edge; 0 for a trading card, ~6 for a sticker
    var borderWidth: CGFloat = 0

    // MARK: Stock

    /// Card color, e.g. a warm white for paper stock; nil uses system grouped
    /// background. Use light/dark pair so text can keep its normal colors in both modes
    var paperColor: Color? = nil

    /// Card-stock texture strength (PaperGrain.metal); 0 is a flat fill
    var paperGrain: Double = 0

    /// Engraved double-rule frame inside the card edge
    var certificateFrame: Bool = false

    /// Frame color; dark ink on light paper, light ink on dark paper
    var frameInk = Color(light: UIColor(red: 0.24, green: 0.21, blue: 0.17, alpha: 0.75),
                         dark: UIColor(red: 0.86, green: 0.81, blue: 0.73, alpha: 0.6))

    // MARK: Motion

    /// Tilt when the touch is at a card edge
    var maxTiltDegrees: Double = 12

    /// 0 is flat (orthographic); higher values exaggerate the near/far edge difference
    var perspective: CGFloat = 0.6

    var pressedScale: CGFloat = 1.04

    /// Fraction of the drag translation the card follows (0 keeps it in place)
    var dragFollow: CGFloat = 0.12

    // MARK: Shine

    /// Foil strength while pressed (FoilShine.metal `amount`)
    var shineStrength: Double = 0.15

    /// Foil stripes across the card
    var bandDensity: Double = 3

    /// Glitter dots that flash at specific tilt angles
    var sparkle: Double = 0.6

    /// White highlight under the touch
    var glare: Double = 0.15

    /// Rainbow color in the foil; 0 is silver, 1 is full rainbow
    var saturation: Double = 0.15

    // MARK: Presets

    static let card = FoilConfiguration()

    static let businessCard = FoilConfiguration(cornerRadius: 6,
                                                paperColor: Color(light: UIColor(red: 0.98, green: 0.97, blue: 0.94, alpha: 1),
                                                                  dark: UIColor(red: 0.16, green: 0.15, blue: 0.14, alpha: 1)),
                                                paperGrain: 0.6,
                                                certificateFrame: true,
                                                maxTiltDegrees: 10,
                                                pressedScale: 1.03)

    static let sticker = FoilConfiguration(cornerRadius: 28,
                                           borderWidth: 6,
                                           maxTiltDegrees: 16,
                                           perspective: 0.8,
                                           pressedScale: 1.06,
                                           dragFollow: 0.2,
                                           shineStrength: 0.5,
                                           bandDensity: 2,
                                           sparkle: 0.9)
}

// MARK: - Color

extension Color {
    /// Resolves to `light` or `dark` with the current interface style
    init(light: UIColor, dark: UIColor) {
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? dark : light })
    }
}
