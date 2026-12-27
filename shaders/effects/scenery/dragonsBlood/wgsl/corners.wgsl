// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    spread: f32,
    wind: f32,
    veil: f32,
    resin: f32,
    sunset: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldTex: texture_2d<f32>;

fn draw(px: vec2f) -> vec4f {
    var v: vec2i = min(vec2i(px),vec2i(1278,1342));
    return vec4f(textureLoad(fieldTex,v,0).x,textureLoad(fieldTex,v+vec2i(1,0),0).x,
                textureLoad(fieldTex,v+vec2i(0,1),0).x,textureLoad(fieldTex,v+vec2i(1,1),0).x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
