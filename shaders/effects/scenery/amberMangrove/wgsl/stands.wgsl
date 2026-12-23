// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    canopy: f32,
    ripples: f32,
    mist: f32,
    tannin: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var listTex: texture_2d<f32>;

// Both eyes reuse the same packed tile coordinates. A lane names
// every occupied group in its strip in strictly near-to-far order.
fn draw(pixel: vec2f) -> vec4f {
    var tile: vec2i = vec2i(pixel);
    var rows: vec3f = vec3f(0.0);
    for (var y: i32 = 0; y < 3; y++) {
        var bits: f32 = 0.0;
        for (var x: i32 = 17; x >= 0; x--) {
            var entry: vec4f = textureLoad(listTex,vec2i(tile.x+x*72,tile.y%48+48*(y+3*(tile.y/48))),0);
            bits = 2.0*bits+step(0.5,dot(entry,vec4f(1.0)));
        }
        rows[y] = bits;
    }
    return vec4f(rows,0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
