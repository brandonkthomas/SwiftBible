//
//  VerseSelection.metal
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-22.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// MARK: Helpers

/// Sine moved into 0...1
static float selectionWave(float x) {
    return 0.5 + 0.5 * sin(x);
}

// MARK: Shaders

/// Pulse traveling diagonally along a verse selection's outline; use with stroke, not fill
///
/// - position: pixel position in points (supplied by SwiftUI)
/// - time: seconds; a fixed value gives a still pattern
/// - base: selection color
/// - edge: color the outline moves toward at the pulse's peak
/// - range: how much of edge to mix in at rest (x) and at the peak (y), 0...1
[[ stitchable ]] half4 selectionEdge(float2 position, float time, half4 base, half4 edge, float2 range) {
    float pulse = selectionWave(dot(position, float2(0.022, 0.03)) - time * 2.1);

    // Squared = shorter bright part, longer rest
    float amount = saturate(mix(range.x, range.y, pulse * pulse));
    return mix(base, edge, half(amount));
}
