//
//  CertificateFrame.swift
//  SwiftFoil
//
//  Created by Brandon Thomas on 2026-12-12.
//

import SwiftUI

/// Engraved frame for `FoilCard`: hairline rule w/ concave (notched)
/// corners + small diamond in each notch
struct CertificateFrame: View {

    // MARK: Properties

    var ink: Color

    // MARK: Properties (Private)

    private let innerInset: CGFloat = 6
    private let notchRadius: CGFloat = 9
    private let diamondSize: CGFloat = 2.5

    /// How far each diamond sits from its corner toward the card center per axis
    private let diamondOffset: CGFloat = 2

    // MARK: Views

    var body: some View {
        ZStack {
            NotchedRectangle(inset: innerInset, notchRadius: notchRadius)
                .stroke(ink, lineWidth: 0.6)

            CornerDiamonds(inset: innerInset, offset: diamondOffset, size: diamondSize)
                .fill(ink)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - NotchedRectangle

/// Inset rectangle... corners curve inward (i.e. quarter circle centered on each corner)
private struct NotchedRectangle: Shape {
    var inset: CGFloat
    var notchRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        let n = min(notchRadius, r.width / 2, r.height / 2)

        var path = Path()
        path.move(to: CGPoint(x: r.minX + n, y: r.minY))
        path.addLine(to: CGPoint(x: r.maxX - n, y: r.minY))
        path.addArc(center: CGPoint(x: r.maxX, y: r.minY), radius: n,
                    startAngle: .degrees(180), endAngle: .degrees(90), clockwise: true)
        path.addLine(to: CGPoint(x: r.maxX, y: r.maxY - n))
        path.addArc(center: CGPoint(x: r.maxX, y: r.maxY), radius: n,
                    startAngle: .degrees(270), endAngle: .degrees(180), clockwise: true)
        path.addLine(to: CGPoint(x: r.minX + n, y: r.maxY))
        path.addArc(center: CGPoint(x: r.minX, y: r.maxY), radius: n,
                    startAngle: .degrees(0), endAngle: .degrees(270), clockwise: true)
        path.addLine(to: CGPoint(x: r.minX, y: r.minY + n))
        path.addArc(center: CGPoint(x: r.minX, y: r.minY), radius: n,
                    startAngle: .degrees(90), endAngle: .degrees(0), clockwise: true)
        path.closeSubpath()
        return path
    }
}

// MARK: - CornerDiamonds

/// 1 small diamond per corner of inset rectangle, nudged toward card center (inside its notch)
private struct CornerDiamonds: Shape {
    var inset: CGFloat
    var offset: CGFloat
    var size: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: inset, dy: inset)
        var path = Path()
        let o = offset
        for corner in [CGPoint(x: r.minX + o, y: r.minY + o), CGPoint(x: r.maxX - o, y: r.minY + o),
                       CGPoint(x: r.maxX - o, y: r.maxY - o), CGPoint(x: r.minX + o, y: r.maxY - o)] {
            path.move(to: CGPoint(x: corner.x, y: corner.y - size))
            path.addLine(to: CGPoint(x: corner.x + size, y: corner.y))
            path.addLine(to: CGPoint(x: corner.x, y: corner.y + size))
            path.addLine(to: CGPoint(x: corner.x - size, y: corner.y))
            path.closeSubpath()
        }
        return path
    }
}

#Preview {
    CertificateFrame(ink: .black.opacity(0.7))
        .frame(width: 320, height: 190)
        .background(Color(red: 0.98, green: 0.97, blue: 0.94))
}
