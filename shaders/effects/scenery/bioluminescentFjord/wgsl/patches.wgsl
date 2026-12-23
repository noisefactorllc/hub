// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    aurora: f32,
    biolum: f32,
    snow: f32,
    ripples: f32,
    stars: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var wallTex: texture_2d<f32>;

// A single load returns the full bilinear cliff patch for a primary,
// reflected or shadow ray. Keep both slopes tied to the same profile.
fn draw(pixel: vec2f) -> vec4f {
    var a: vec2i = vec2i(pixel);
    var b: vec2i = vec2i(min(a.x+1,639),(a.y+1)%960);
    return vec4f(textureLoad(wallTex,a,0).x,textureLoad(wallTex,vec2i(b.x,a.y),0).x,
                textureLoad(wallTex,vec2i(a.x,b.y),0).x,textureLoad(wallTex,b,0).x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
