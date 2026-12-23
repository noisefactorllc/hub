// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    inclination: f32,
    bank: f32,
    eclipse: f32,
    shear: f32,
    ice: f32,
    debris: f32,
    focus: f32,
    corona: f32,
    halo: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var flowTex: texture_2d<f32>;

fn cell(pos: vec2i) -> vec4f {
    return textureLoad(flowTex,pos & vec2i(511,127),0);
}

// Backward divergence pairs with the forward pressure gradient.
fn draw(pixel: vec2f) -> vec4f {
    var q: vec2i = vec2i(pixel);
    var c: vec4f = cell(q);
    var div: f32 = c.x-cell(q-vec2i(1,0)).x+c.y-cell(q-vec2i(0,1)).y;
    return vec4f(c.xy,div,c.w);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
