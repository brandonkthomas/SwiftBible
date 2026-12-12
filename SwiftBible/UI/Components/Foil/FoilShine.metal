//
//  FoilShine.metal
//  SwiftFoil
//
//  Created by Brandon Thomas on 2026-12-11.
//

#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// MARK: Helpers

/// Smooth rainbow from one number (Inigo Quilez cosine palette); wraps every 1.0
static float3 spectrum(float t) {
    return 0.5 + 0.5 * cos(6.28318 * (t + float3(0.0, 0.33, 0.67)));
}

/// Mixes a color toward its own luminance; amount 0 is gray, 1 is unchanged
static float3 desaturate(float3 c, float amount) {
    return mix(float3(dot(c, float3(0.2126, 0.7152, 0.0722))), c, amount);
}

/// Pseudo-random 0...1 per grid cell
static float hash21(float2 p) {
    return fract(sin(dot(p, float2(12.9898, 78.233))) * 43758.5453);
}

// MARK: Shader

/// Holographic foil for SwiftUI `colorEffect`.
///
/// - position: pixel position in points (supplied by SwiftUI)
/// - color: premultiplied source color (supplied by SwiftUI)
/// - size: card size in points
/// - tilt: touch position, -1...1 per axis; (0, 0) is the card center
/// - amount: overall strength; 0 returns the source unchanged
/// - bandDensity: rainbow rings across the card
/// - sparkle: glitter strength
/// - saturation: 0 is silver foil, 1 is full rainbow
/// - glare: white highlight under the touch
[[ stitchable ]] half4 foilShine(float2 position, half4 color,
                                 float2 size, float2 tilt, float amount,
                                 float bandDensity, float sparkle, float glare,
                                 float saturation) {
    if (color.a == 0 || amount <= 0) {
        return color;
    }

    float2 uv = position / size;
    float2 p = (uv - 0.5) * float2(size.x / size.y, 1.0);

    // Light source sits opposite touch
    float2 light = -tilt * 0.6;
    float d = length(p - light);

    // Foil only visible near reflection of light
    float sheen = 1.0 - smoothstep(0.0, 1.1, d);

    // Rainbow runs mostly along a diagonal, warped slightly by distance from
    // the light .. so bands curve instead of creating bullseye
    float diagonal = dot(p, float2(0.8, 0.6));
    float hue = diagonal * bandDensity * 0.5 + d * 0.35 + dot(tilt, float2(0.25, 0.15));
    // Pull the rainbow toward its own brightness so the stripes stay but read as silver
    float3 rainbow = desaturate(spectrum(hue), saturation);

    // Brighter stripes inside rainbow give it a banded foil texture
    float stripes = 0.5 + 0.5 * cos(6.28318 * (diagonal * bandDensity + d * 0.5 - dot(tilt, float2(0.5, 0.5))));
    float mask = sheen * (0.45 + 0.55 * stripes);

    // Glitter -- 1 candidate dot per 5 pt cell that turns on for a narrow tilt range
    float cellSize = 5.0;
    float2 cell = floor(position / cellSize);
    float seed = hash21(cell);
    float phase = fract(seed * 7.0 + dot(tilt, float2(1.3, 0.9)));
    float dotShape = 1.0 - smoothstep(0.2, 1.4, length(position - (cell + 0.5) * cellSize));
    float glitter = smoothstep(0.93, 1.0, phase) * dotShape * sparkle * (0.3 + 0.7 * sheen);

    // Soft highlight under the finger
    float2 touch = (tilt + 1.0) * 0.5;
    float highlight = pow(saturate(1.0 - length(uv - touch) * 1.6), 3.0) * glare;

    // Unpremultiply, tint, re-premultiply
    // Dark pixels take screen-style tint (brightens toward the rainbow);
    // light pixels take a multiply-style tint (darkens toward it)
    // This is so that the foil shows on light/dark cards & black text stays black
    float3 rgb = float3(color.rgb) / float(color.a);
    float luminance = dot(rgb, float3(0.2126, 0.7152, 0.0722));
    float3 screened = 1.0 - (1.0 - rgb) * (1.0 - rainbow * 0.6);
    float3 multiplied = rgb * rainbow;
    float3 foil = mix(screened, multiplied, luminance);

    float3 result = mix(rgb, foil, saturate(mask * amount));

    // Glitter is tinted so it reads on white; highlight is additive
    float3 glitterColor = mix(float3(1.0), desaturate(spectrum(seed), saturation), 0.5);
    result = mix(result, glitterColor, saturate(glitter * amount * 2.0));
    result += highlight * saturate(amount);

    return half4(half3(saturate(result)) * color.a, color.a);
}
