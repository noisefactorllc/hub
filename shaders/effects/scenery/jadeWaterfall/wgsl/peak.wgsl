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
@group(0) @binding(1) var quadTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var start: vec2i = vec2i(pixel)*8;
    var hi: vec4f = vec4f(-100.0);
    for (var j: i32 = 0; j < 8; j++) {
        for (var i: i32 = 0; i < 8; i++) {
            hi = max(hi,textureLoad(quadTex,start+vec2i(i,j),0));
        }
    }
    return vec4f(max(max(hi.x,hi.y),max(hi.z,hi.w)));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
