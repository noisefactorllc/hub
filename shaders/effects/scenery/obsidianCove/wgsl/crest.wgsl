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
@group(0) @binding(1) var tideTex: texture_2d<f32>;

fn depths(p: vec2i) -> vec2f {
    return textureLoad(tideTex,vec2i(p.x,p.y%576),0).xy;
}

// Store adjacent heights together for the intersection search.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2i = vec2i(pixel);
    var band: i32 = p.y/576;
    p = vec2i(p.x,p.y%576);
    var a: vec2f = depths(p);
    var b: vec2f = depths(p+vec2i(1,0));
    var c: vec2f = depths(p+vec2i(0,1));
    var e: vec2f = depths(p+vec2i(1,1));
    if (band==1) { return vec4f(a.y,b.y,c.y,e.y); }
    return vec4f(a.x,b.x,c.x,e.x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
