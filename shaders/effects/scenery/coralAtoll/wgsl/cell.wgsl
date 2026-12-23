// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    caustics: f32,
    coral: f32,
    clarity: f32,
    surface: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;

// Coefficients of h(s,t) = x + y*s + z*t + w*s*t within a bed cell.
fn draw(pixel: vec2f) -> vec4f {
    var i: vec2i = vec2i(pixel);
    var l: i32 = max(i.x-1,0);
    var r: i32 = min(i.x,575);
    var a: f32 = textureLoad(bedTex,vec2i(l,i.y),0).x;
    var b: f32 = textureLoad(bedTex,vec2i(r,i.y),0).x;
    var c: f32 = textureLoad(bedTex,vec2i(l,i.y+1),0).x;
    var d: f32 = textureLoad(bedTex,vec2i(r,i.y+1),0).x;
    return vec4f(a,b-a,c-a,a-b-c+d);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
