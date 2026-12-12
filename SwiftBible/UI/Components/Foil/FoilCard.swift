//
//  FoilCard.swift
//  SwiftFoil
//
//  Created by Brandon Thomas on 2026-12-11.
//

import SwiftUI

/// Wraps any content in a card that tilts toward the touch point and shows a
/// foil shine while pressed
struct FoilCard<Content: View>: View {

    // MARK: Properties

    var configuration: FoilConfiguration = .card
    @ViewBuilder var content: Content

    // MARK: Properties (Private)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Card size, used to normalize the touch location
    @State private var size: CGSize = .zero

    /// Resets automatically when the gesture ends or is cancelled (e.g. a sheet
    /// interrupts it), with a bouncy settle back to flat
    @GestureState(resetTransaction: Transaction(animation: .bouncy(duration: 0.6, extraBounce: 0.2)))
    private var touch: Touch?

    /// A tap ends before the press spring gets anywhere, so taps play a short
    /// press-and-release pulse instead: 0 at rest, 1 at the bottom of the press
    @State private var tapPulse: CGFloat = 0
    @State private var tapTilt: CGPoint = .zero

    /// Set on the first drag change; used to tell a tap from a hold
    @State private var pressStart: Date?

    private var isPressed: Bool { touch != nil }

    /// 0 at rest, 1 fully pressed (held, or at the peak of a tap pulse)
    private var pressAmount: CGFloat { isPressed ? 1 : tapPulse }

    /// Touch position in -1...1 on both axes; (0, 0) is the center, (1, 1) the bottom-trailing corner
    private var tilt: CGPoint {
        touch?.tilt ?? CGPoint(x: tapTilt.x * tapPulse, y: tapTilt.y * tapPulse)
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: configuration.cornerRadius, style: .continuous)
    }

    // MARK: Views

    var body: some View {
        content
            .background { cardStock }
//            .glassEffect(.regular, in: .rect(cornerRadius: configuration.cornerRadius))
            .overlay {
                if configuration.borderWidth > 0 {
                    shape.strokeBorder(.white, lineWidth: configuration.borderWidth)
                }
            }
            .modifier(FoilShineEffect(tiltX: tilt.x,
                                      tiltY: tilt.y,
                                      amount: configuration.shineStrength * pressAmount,
                                      size: size,
                                      configuration: configuration))
            .clipShape(shape)
            .compositingGroup()
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .scaleEffect(1 + (configuration.pressedScale - 1) * motion(pressAmount))
            .modifier(FoilTiltEffect(tiltX: tilt.x,
                                     tiltY: tilt.y,
                                     maxDegrees: motion(configuration.maxTiltDegrees),
                                     perspective: configuration.perspective))
            .shadow(color: .black.opacity(0.15 + 0.1 * pressAmount),
                    radius: 12 + 12 * pressAmount,
                    x: -tilt.x * motion(10),
                    y: 8 - tilt.y * motion(10))
            .contentShape(shape)
            .gesture(dragGesture)
            .offset(touch?.follow ?? .zero)
            .sensoryFeedback(.impact(weight: .light), trigger: isPressed) { _, pressed in pressed }
    }

    /// Card fill (optionally textured paper) w/ optional certificate frame on top
    private var cardStock: some View {
        ZStack {
            shape
                .fill(configuration.paperColor ?? Color(.secondarySystemGroupedBackground))
                .colorEffect(ShaderLibrary.paperGrain(.float(configuration.paperGrain)),
                             isEnabled: configuration.paperGrain > 0)

            if configuration.certificateFrame {
                CertificateFrame(ink: configuration.frameInk)
            }
        }
    }

    // MARK: Gesture

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($touch) { value, state, transaction in
                transaction.animation = .interactiveSpring(response: 0.2, dampingFraction: 0.8)
                state = Touch(tilt: normalized(value.location),
                              follow: CGSize(width: value.translation.width * motion(configuration.dragFollow),
                                             height: value.translation.height * motion(configuration.dragFollow)))
            }
            .onChanged { value in
                if pressStart == nil { pressStart = value.time }
            }
            .onEnded { value in
                defer { pressStart = nil }
                guard let pressStart,
                      value.time.timeIntervalSince(pressStart) < 0.25,
                      hypot(value.translation.width, value.translation.height) < 8 else { return }
                playTapPulse(at: normalized(value.location))
            }
    }

    /// Quick dip toward the tapped point, then a bouncy release
    private func playTapPulse(at point: CGPoint) {
        tapTilt = point
        withAnimation(.snappy(duration: 0.12)) {
            tapPulse = 1
        } completion: {
            withAnimation(.bouncy(duration: 0.5, extraBounce: 0.25)) {
                tapPulse = 0
            }
        }
    }

    // MARK: Helpers (Private)

    private func normalized(_ location: CGPoint) -> CGPoint {
        guard size.width > 0, size.height > 0 else { return .zero }
        return CGPoint(x: min(1, max(-1, location.x / size.width * 2 - 1)),
                       y: min(1, max(-1, location.y / size.height * 2 - 1)))
    }

    /// Zeroes motion amounts when Reduce Motion is on
    private func motion<T: Numeric>(_ value: T) -> T {
        reduceMotion ? .zero : value
    }
}

// MARK: - Touch

private struct Touch {
    var tilt: CGPoint
    var follow: CGSize
}

// MARK: - FoilTiltEffect

/// Tilts the card so the pressed point recedes. Animatable on the touch point,
/// not on angle + axis: animating `rotation3DEffect` directly interpolates the
/// axis vector, and from rest (1, 0, 0) to a bottom-edge touch (-1, 0, 0) that
/// passes through zero, holding the card flat and then snapping it
@Animatable
private struct FoilTiltEffect: ViewModifier {
    var tiltX: CGFloat
    var tiltY: CGFloat
    @AnimatableIgnored var maxDegrees: Double
    @AnimatableIgnored var perspective: CGFloat

    func body(content: Content) -> some View {
        let magnitude = min(1, hypot(tiltX, tiltY))

        // Axis perpendicular to the touch direction. Verified by rendering:
        // +angle about y moves the trailing edge away, +angle about x moves the top edge away
        content.rotation3DEffect(.degrees(maxDegrees * magnitude),
                                 axis: magnitude == 0 ? (x: 1, y: 0, z: 0) : (x: -tiltY, y: tiltX, z: 0),
                                 perspective: perspective)
    }
}

// MARK: - FoilShineEffect

/// Applies FoilShine.metal. Animatable so the shader's tilt and strength follow
/// the same springs as the rotation; plain shader arguments would jump to their
/// final values on release
@Animatable
private struct FoilShineEffect: ViewModifier {
    var tiltX: CGFloat
    var tiltY: CGFloat
    var amount: CGFloat
    @AnimatableIgnored var size: CGSize
    @AnimatableIgnored var configuration: FoilConfiguration

    func body(content: Content) -> some View {
        content.colorEffect(ShaderLibrary.foilShine(.float2(size),
                                                    .float2(tiltX, tiltY),
                                                    .float(amount),
                                                    .float(configuration.bandDensity),
                                                    .float(configuration.sparkle),
                                                    .float(configuration.glare),
                                                    .float(configuration.saturation)),
                            isEnabled: amount > 0.001)
    }
}

#Preview {
    FoilCard {
        Text("Foil")
            .font(.largeTitle.bold())
            .padding(48)
    }
}
