//
//  PaperGrain.metal
//  SwiftFoil
//
//  Created by Brandon Thomas on 2026-12-12.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// MARK: Helpers

/// Pseudo-random 0...1 per grid cell
static float paperHash(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

/// Smooth 0...1 noise; 1 feature per unit
static float valueNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    return mix(mix(paperHash(i), paperHash(i + float2(1, 0)), u.x),
               mix(paperHash(i + float2(0, 1)), paperHash(i + float2(1, 1)), u.x), u.y);
}

/// 3 octaves of value noise, 0...1
static float fbm(float2 p) {
    return 0.55 * valueNoise(p) + 0.3 * valueNoise(p * 2.1 + 17.0) + 0.15 * valueNoise(p * 4.3 + 41.0);
}

static float2 rotate(float2 p, float angle) {
    float c = cos(angle);
    float s = sin(angle);
    return float2(c * p.x - s * p.y, s * p.x + c * p.y);
}

// MARK: Shader

/// Uncoated cardstock texture for SwiftUI `colorEffect`
/// Shades source color only so it works on any paper tint
///
/// - position: pixel position in points (supplied by SwiftUI)
/// - color: premultiplied source color (supplied by SwiftUI)
/// - strength: 0 returns the source unchanged; 1 is a heavy stock
[[ stitchable ]] half4 paperGrain(float2 position, half4 color, float strength) {
    if (color.a == 0 || strength <= 0) {
        return color;
    }

    // Speckle -- half-point cells
    float speckle = paperHash(floor(position * 2.0)) - 0.5;

    // Mottling -- broad uneven density in pulp
    float mottle = fbm(position / 36.0) - 0.5;

    // Fibers -- coordinates are warped first so strands curve instead of lining up
    float2 warp = float2(fbm(position / 9.0), fbm(position / 9.0 + 23.0)) * 6.0;
    float fiberA = valueNoise(rotate(position + warp, 0.6) * float2(0.6, 0.11));
    float fiberB = valueNoise(rotate(position + warp, -1.0) * float2(0.55, 0.1) + 9.0);
    float fibers = max(smoothstep(0.86, 0.98, fiberA), smoothstep(0.87, 0.99, fiberB));

    float shade = 1.0 + strength * (speckle * 0.06 + mottle * 0.07 - fibers * 0.025);

    float3 rgb = float3(color.rgb) / float(color.a) * shade;
    return half4(half3(saturate(rgb)) * color.a, color.a);
}
