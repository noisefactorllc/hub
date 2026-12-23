// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    lavender: f32,
    sunlight: f32,
    breeze: f32,
    haze: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var curlsTex: texture_2d<f32>;

// Pack adjacent slices together, with a periodic one-texel apron
// so interpolation across a tile edge never reads a different slice.
fn draw(pixel: vec2f) -> vec4f {
    var tile: vec2f = floor(pixel/65.0);
    var off: vec2f = fract((floor(pixel)-tile*65.0)/64.0)*64.0;
    var z: f32 = fract((tile.x+8.0*tile.y+1.0)/64.0)*64.0;
    var nextTile: vec2f = vec2f(fract(z/8.0)*8.0,floor(z/8.0));
    var a: vec4f = textureLoad(curlsTex,vec2i(tile*64.0+off),0);
    var b: vec4f = textureLoad(curlsTex,vec2i(nextTile*64.0+off),0);
    return vec4f(a.x,b.x,a.y,b.y);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
