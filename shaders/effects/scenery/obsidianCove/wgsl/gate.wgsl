// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    surf: f32,
    foam: f32,
    basalt: f32,
    horizonGlow: f32,
    mist: f32,
    exposure: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var ringTex: texture_2d<f32>;

// Each pixel holds the first and last possible occupied radial interval.
fn draw(pixel: vec2f) -> vec4f {
    var slope0: f32 = (floor(pixel.y)-64.0)/32.0;
    var slope1: f32 = slope0+0.03125;
    var span: vec2f = vec2f(100.0,-1.0);
    for (var i: i32 = 0; i<37; i++) {
        var h: vec3f = textureLoad(ringTex,vec2i(i32(pixel.x),i),0).xyz;
        var lo: f32 = slope0*f32(i)+min(slope0,0.0);
        var hi: f32 = slope1*f32(i)+max(slope1,0.0);
        if (lo<=h.x || (hi>=h.y && lo<=h.z)) {
            span.x = min(span.x,f32(i));
            span.y = f32(i+1);
        }
    }
    return vec4f(span,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
