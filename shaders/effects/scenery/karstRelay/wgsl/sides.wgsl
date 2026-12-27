// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sag: f32,
    sunrise: f32,
    overgrowth: f32,
    haze: f32,
    enamel: f32,
    swing: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var karstTex: texture_2d<f32>;

// Horizontal pairs at consecutive rows provide both bilinear patches.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2i = vec2i(pixel);
    var b: vec2i = vec2i(min(1023,p.x+1),p.y);
    return vec4f(textureLoad(karstTex,p,0).xy,textureLoad(karstTex,b,0).xy);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
