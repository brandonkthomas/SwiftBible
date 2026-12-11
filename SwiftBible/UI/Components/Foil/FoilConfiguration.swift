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

    // MARK: Motion

    /// Tilt when the touch is at a card edge
    var maxTiltDegrees: Double = 12

    /// 0 is flat (orthographic); higher values exaggerate the near/far edge difference
    var perspective: CGFloat = 0.6

    var pressedScale: CGFloat = 1.04

    /// Fraction of the drag translation the card follows (0 keeps it in place)
    var dragFollow: CGFloat = 0.12

    // MARK: Shine

    /// Rainbow strength while pressed (FoilShine.metal `amount`)
    var shineStrength: Double = 0.15

    /// Rainbow rings across the card
    var bandDensity: Double = 3

    /// Glitter dots that flash at specific tilt angles
    var sparkle: Double = 0.4

    /// White highlight under the touch
    var glare: Double = 0.15

    // MARK: Presets

    static let card = FoilConfiguration()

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
