//
//  VerseHighlight.metal
//  SwiftBible
//
//  Created by Brandon Thomas on 2026-12-22.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// MARK: Helpers

/// Pseudo-random 0...1 per cell; avoids sin, which is slower
static float markerHash(float2 p) {
    float3 q = fract(float3(p.xyx) * 0.1031);
    q += dot(q, q.yzx + 33.33);
    return fract((q.x + q.y) * q.z);
}

/// Smooth 0...1 noise along x; each row is its own independent pattern
static float markerNoise(float x, float row) {
    float cell = floor(x);
    float f = x - cell;
    return mix(markerHash(float2(cell, row)),
               markerHash(float2(cell + 1.0, row)),
               f * f * (3.0 - 2.0 * f));
}

// MARK: Shader

/// One hand-drawn marker stroke (one verse on one line); never animated
///
/// - position: pixel position in points (supplied by SwiftUI)
/// - bounds: x, y, width, height of the filled rect; keeps the texture attached to the text
/// - color: premultiplied highlight color
/// - seed: picks the stroke's shape, so neighboring strokes differ
/// - inset: space between bounds and the stroke's average edge; room for the edges to wander
[[ stitchable ]] half4 highlightMarker(float2 position, float4 bounds, half4 color,
                                       float seed, float2 inset) {
    if (color.a <= 0) {
        return half4(0);
    }

    float bumps = 0.3;
    float pokes = 1.2;
    float pokeSpacing = 0.2;
    float widthWaviness1 = 1;
    float widthWaviness2 = 1.2;

    float2 size = max(bounds.zw - 2.0 * inset, 1.0);
    float2 p = position - bounds.xy - inset;

    // Strokes aren't level: each rises or falls up to 1 pt from start to end
    float tilt = (markerHash(float2(seed, 3.0)) - 0.5) * 2.0;
    float slope = tilt * (p.x / size.x - 0.5);

    // Long edges: slow drift + small wobble
    float top = slope
        + (markerNoise(p.x * 0.035, seed) - 0.5) * widthWaviness1
        + (markerNoise(p.x * 0.30, seed + 11.0) - 0.5) * bumps;
    float bottom = size.y + slope
        + (markerNoise(p.x * 0.03, seed + 23.0) - 0.5) * widthWaviness2
        + (markerNoise(p.x * 0.27, seed + 31.0) - 0.5) * bumps;
    float dy = min(p.y - top, bottom - p.y);
    if (dy < -0.5) {
        return half4(0);
    }

    // Slanted, slightly ragged ends; only calculated close to an end
    float dx = 10.0;
    float end = min(p.x, size.x - p.x);
    if (end < 8.0) {
        bool isStart = p.x < size.x * 0.5;
        float lean = (p.y / size.y - 0.5) * (isStart ? -3.0 : 3.0);
        float ragged = (markerNoise(p.y * pokeSpacing, seed + (isStart ? 47.0 : 48.0)) - 0.5) * pokes;
        dx = end + lean + ragged + 1.0;
        if (dx < -0.5) {
            return half4(0);
        }
    }

    // Distance inside the stroke's edge, w/ rounded corners
    float d = min(min(dx, dy), 3.0 - length(max(3.0 - float2(dx, dy), 0.0)));
    float coverage = smoothstep(-0.5, 0.5, d);

    // Ink: streaks along the stroke, uneven patches, darker where it pools at the edges
    float streak = markerNoise(p.y * 0.8 + slope, seed + 61.0);
    float strokeLines = 0.08 * streak;

    float patch = markerNoise(p.x * 0.05, seed + 71.0 + floor(p.y * 0.35));
    float wideBands = 0.04 * patch;
    float baseOpacity = 0.80;

    float pool = 1.0 - smoothstep(0.0, 2.2, d);
    float ink = baseOpacity + strokeLines + wideBands + 0.28 * pool;

    // Color is premultiplied: scaling all 4 channels scales its opacity (never past opaque)
    ink = min(ink, 1.0 / float(color.a));
    return color * half(coverage * ink);
}
