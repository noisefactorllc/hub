// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunlight: f32,
    ripples: f32,
    mist: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var quarryTex: texture_2d<f32>;

fn samplePore(p: vec2i) -> vec3f {
    return textureLoad(quarryTex,(p+vec2i(768))%vec2i(768),0).xyz;
}

fn draw(pixel: vec2f) -> vec4f {
    var p: vec2i = vec2i(pixel);
    var f: vec3f = samplePore(p);
    var u: f32 = samplePore(p+vec2i(1,0)).x-samplePore(p-vec2i(1,0)).x;
    var v: f32 = samplePore(p+vec2i(0,1)).x-samplePore(p-vec2i(0,1)).x;
    return vec4f(f.yz,vec2f(u,v));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
