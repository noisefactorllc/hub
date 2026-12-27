// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    spray: f32,
    daylight: f32,
    caustics: f32,
    breakers: f32,
    cloudsHigh: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var coralTex: texture_2d<f32>;

// Pack the four height samples for each bilinear reef patch together.
// Refraction can then advance with one dependent read per step.
fn draw(pixel: vec2f) -> vec4f {
    var a: vec2i = vec2i(pixel);
    var b: vec2i = (a+vec2i(1))%vec2i(864,576);
    return vec4f(textureLoad(coralTex,a,0).x,textureLoad(coralTex,vec2i(b.x,a.y),0).x,
                textureLoad(coralTex,vec2i(a.x,b.y),0).x,textureLoad(coralTex,b,0).x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
