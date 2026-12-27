// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    blossom: f32,
    sunbeams: f32,
    breeze: f32,
    moss: f32,
    petals: f32,
    drift: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var gardenTex: texture_2d<f32>;

// Box-filter premultiplied petals and leaves once. Blend by projected
// leaf size so close blades keep their full edge and distant ones settle.
fn draw(pixel: vec2f) -> vec4f {
    var i: vec2i = vec2i(floor(pixel))*2;
    return 0.25*(textureLoad(gardenTex,i,0)+textureLoad(gardenTex,i+vec2i(1,0),0)
              +textureLoad(gardenTex,i+vec2i(0,1),0)+textureLoad(gardenTex,i+vec2i(1),0));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
