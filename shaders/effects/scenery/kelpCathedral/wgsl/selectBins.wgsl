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
@group(0) @binding(1) var maskTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var groups: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i<24; i++) {
        var b: vec4f = textureLoad(maskTex,vec2i(pixel)+vec2i(96*i,0),0);
        groups += f32(1u<<u32(i))*step(vec4f(0.5),b);
    }
    return groups;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
