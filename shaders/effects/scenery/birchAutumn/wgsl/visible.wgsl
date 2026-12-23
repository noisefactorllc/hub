// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    canopy: f32,
    sunbeams: f32,
    leaves: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var listTex: texture_2d<f32>;

// Only visit groups which contribute to the current tile. The lanes
// are ordered by distance so the nearest solid trunk ends traversal.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2i = vec2i(pixel);
    var lanes: vec4f = vec4f(0.0);
    for (var j: i32 = 0; j<4; j++) {
        var bits: f32 = 0.0;
        for (var i: i32 = 23; i>=0; i--) {
            var m: vec4f = textureLoad(listTex,p+vec2i(64*i,44*j),0);
            bits = bits*2.0+step(1.0,dot(m,vec4f(1.0)));
        }
        lanes[j] = bits;
    }
    return lanes;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
