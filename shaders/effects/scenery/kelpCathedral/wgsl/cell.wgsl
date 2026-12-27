// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    surge: f32,
    altitude: f32,
    sunrays: f32,
    kelpGlow: f32,
    clarity: f32,
    school: f32,
    plankton: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var reefTex: texture_2d<f32>;

// Save the height corners of each interpolation cell together.
fn draw(pixel: vec2f) -> vec4f {
    var a: vec2i = vec2i(pixel);
    var b: vec2i = vec2i((a.x+1)%336,min(505,a.y+1));
    return vec4f(textureLoad(reefTex,a,0).x,textureLoad(reefTex,vec2i(b.x,a.y),0).x,textureLoad(reefTex,vec2i(a.x,b.y),0).x,textureLoad(reefTex,b,0).x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
