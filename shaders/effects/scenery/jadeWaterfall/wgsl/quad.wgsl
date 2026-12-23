// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    cascades: f32,
    emerald: f32,
    sunbeams: f32,
    moss: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var p: vec2i = vec2i(pixel);
    var high: i32 = min(1183,p.x+1);
    var top: i32 = (p.y+1)%576;
    return vec4f(textureLoad(landTex,p,0).x,
                textureLoad(landTex,vec2i(high,p.y),0).x,
                textureLoad(landTex,vec2i(p.x,top),0).x,
                textureLoad(landTex,vec2i(high,top),0).x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
