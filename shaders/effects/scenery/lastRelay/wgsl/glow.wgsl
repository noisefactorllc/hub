// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    scan: f32,
    ion: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

// Quarter-resolution selective bloom for lightning plasma and crimson beacons.
fn draw(uv: vec2f) -> vec4f {
    var dims: vec2i = vec2i(textureDimensions(worldTex, 0));
    var hi: vec2i = dims - vec2i(1);
    var center: vec2f = uv * vec2f(dims);
    var sum: vec3f = vec3f(0.0);
    var wSum: f32 = 0.0;
    var scale: f32 = f32(dims.y) / 720.0;

    for (var i: i32 = 0; i < 16; i++) {
        var fi: f32 = f32(i);
        var a: f32 = fi * 2.3999632;
        var rad: f32 = (1.6 + 1.55 * sqrt(fi)) * scale * 2.2;
        var tap: vec2i = clamp(vec2i(round(center + vec2f(cos(a), sin(a)) * rad)), vec2i(0), hi);
        var c: vec3f = textureLoad(worldTex, tap, 0).rgb;
        var lum: f32 = max(c.r, max(c.g, c.b));
        var soft: f32 = smoothstep(0.68, 2.2, lum);
        var w: f32 = 1.0 / (1.0 + 0.14 * fi);
        sum += c * soft * w;
        wSum += w;
    }
    return vec4f(sum / max(0.001, wSum), 1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
