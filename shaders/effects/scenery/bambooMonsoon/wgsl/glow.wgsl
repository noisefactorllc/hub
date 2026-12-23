// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    rain: f32,
    lanterns: f32,
    mist: f32,
    wind: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

fn pickGlow(c: vec3f) -> vec3f {
    var l: f32 = dot(c, vec3f(0.24, 0.68, 0.08));
    var w: f32 = smoothstep(0.65, 1.95, l);
    return max(c, vec3f(0.0)) * w;
}

fn draw(uv: vec2f) -> vec4f {
    var dims: vec2i = vec2i(textureDimensions(worldTex, 0));
    var fDims: vec2f = vec2f(dims);
    var acc: vec3f = vec3f(0.0);
    var wSum: f32 = 0.0;
    for (var dy: i32 = -2; dy <= 2; dy++) {
        for (var dx: i32 = -2; dx <= 2; dx++) {
            var w: f32 = exp(-0.22 * f32(dx * dx + dy * dy));
            var suv: vec2f = clamp(uv + vec2f(f32(dx), f32(dy)) * 3.0 / fDims, vec2f(0.001), vec2f(0.999));
            var p: vec2i = clamp(vec2i(suv * fDims), vec2i(0), dims - vec2i(1));
            acc += pickGlow(textureLoad(worldTex, p, 0).rgb) * w;
            wSum += w;
        }
    }
    return vec4f(acc / max(0.001, wSum), 1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x, 1.0 - uv.y));
}
