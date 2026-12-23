// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    rapids: f32,
    maple: f32,
    mist: f32,
    sunbeams: f32,
    leaves: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var listTex: texture_2d<f32>;

// Store a mask of occupied groups in each strip, ordered along the river.
fn draw(pixel: vec2f) -> vec4f {
    var tile: vec2i = vec2i(pixel);
    var rows: vec3f = vec3f(0.0);
    for (var y: i32 = 0; y < 2; y++) {
        var bits: f32 = 0.0;
        for (var x: i32 = 13; x >= 0; x--) {
            var entry: vec4f = textureLoad(listTex,vec2i(tile.x+(x+14*y)*72,tile.y),0);
            bits = 2.0*bits+step(0.5,dot(entry,vec4f(1.0)));
        }
        rows[y] = bits;
    }
    return vec4f(rows,0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
