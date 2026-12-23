//
//  ColorHelpers.swift
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-22.
//

import Foundation
import SwiftUI

extension Color {
    func adjustedSaturation(_ amount: Double) -> Color {
        let ui = UIColor(self)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0

        ui.getHue(&h, saturation: &s, brightness: &b, alpha: &a)

        let newS = min(max(s + amount, 0), 1)
        
        return Color(hue: h, saturation: newS, brightness: b, opacity: a)
    }
}
