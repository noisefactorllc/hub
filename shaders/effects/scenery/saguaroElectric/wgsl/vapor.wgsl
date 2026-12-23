// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunset: f32,
    lightning: f32,
    rain: f32,
    spines: f32,
    wind: f32,
    blossoms: f32,
    petals: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var densityTex: texture_2d<f32>;

// Duplicate the first row and column at the tile seams. The next
// slice is the upper endpoint of the trilinear interpolation.
fn draw(pixel: vec2f) -> vec4f {
    var px: vec2i = vec2i(pixel);
    var tile: vec2i = px/65;
    var k: i32 = (tile.x+8*tile.y+1)%64;
    var next: vec2i = px-65*tile+65*vec2i(k%8,k/8);
    var a: vec2f = textureLoad(densityTex,px,0).xy;
    var b: vec2f = textureLoad(densityTex,next,0).xy;
    return vec4f(a.x,b.x,a.y,b.y);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
