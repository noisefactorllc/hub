// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    aurora: f32,
    lichen: f32,
    foliage: f32,
    ripples: f32,
    stars: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

// Keep the bilinear patch together for a single fetch per ray cell.
fn draw(pixel: vec2f) -> vec4f {
    var a: vec2i = vec2i(pixel);
    var b: vec2i = vec2i(min(a.x+1,1151),(a.y+1)%768);
    return vec4f(textureLoad(landTex,a,0).x,textureLoad(landTex,vec2i(b.x,a.y),0).x,
                textureLoad(landTex,vec2i(a.x,b.y),0).x,textureLoad(landTex,b,0).x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
