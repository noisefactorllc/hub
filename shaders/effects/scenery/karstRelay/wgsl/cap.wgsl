// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sag: f32,
    sunrise: f32,
    overgrowth: f32,
    haze: f32,
    enamel: f32,
    swing: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sideTex: texture_2d<f32>;

// A tile can be discarded if even its closest wall or highest
// roof cannot meet the segment. Include the border for interpolation.
fn draw(pixel: vec2f) -> vec4f {
    var base: vec2i = vec2i(pixel)*8;
    var extent: vec2f = vec2f(-91.0);
    for (var j: i32 = 0; j<9; j++) {
        for (var i: i32 = 0; i<8; i++) {
            var h: vec4f = textureLoad(sideTex,vec2i(base.x+i,(base.y+j) & 511),0);
            var wall: vec2f = vec2f(-min(h.x,h.z),max(h.y,h.w));
            extent = max(extent,wall);
        }
    }
    return vec4f(extent,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
