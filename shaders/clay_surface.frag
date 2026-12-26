#version 460 core
#include <flutter/runtime_effect.glsl>

precision highp float;

uniform float uGrain;   // 0: fine polymer-clay tactile grain intensity (e.g. 0.035)
uniform float uWarmth;  // 1: subtle warm subsurface clay tint (0.0..1.0)

out vec4 fragColor;

// High-frequency hash & value noise (100% translation-invariant in screen space)
float hash21(vec2 p) {
    p = fract(p * vec2(234.34, 435.345));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

float vnoise(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash21(i);
    float b = hash21(i + vec2(1.0, 0.0));
    float c = hash21(i + vec2(0.0, 1.0));
    float d = hash21(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

void main() {
    vec2 frag = FlutterFragCoord().xy;

    // Silky velvety polymer-clay micro-grain (soft dual-frequency matte finish)
    float soft = vnoise(frag * 0.65);
    float fine = vnoise(frag * 1.45 + vec2(11.7, 5.3));
    float grain = (soft * 0.55 + fine * 0.45) - 0.5;

    // IMPORTANT: Flutter fragment shaders expect PREMULTIPLIED ALPHA (rgb * a)!
    if (grain >= 0.0) {
        vec3 hi = mix(vec3(1.0), vec3(1.0, 0.98, 0.94), uWarmth);
        float a = clamp(grain * uGrain * 2.6, 0.0, 0.14);
        fragColor = vec4(hi * a, a);
    } else {
        vec3 lo = mix(vec3(0.06, 0.04, 0.18), vec3(0.16, 0.08, 0.12), uWarmth);
        float a = clamp((-grain) * uGrain * 2.2, 0.0, 0.12);
        fragColor = vec4(lo * a, a);
    }
}
