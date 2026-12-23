// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    icebergs: f32,
    glacierBlue: f32,
    ripples: f32,
    twilight: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var stonesTex: texture_2d<f32>;

// Adjacent maxima share boundary nodes. Wrap the last column across
// the shore so a wet pebble on the loop seam can still occlude a ray.
fn draw(pixel: vec2f) -> vec4f {
    var base: vec2i = vec2i(pixel)*8;
    var hi: f32 = -100.0;
    for (var y: i32 = 0; y <= 8; y++) {
        for (var x: i32 = 0; x <= 8; x++) {
            var v: vec2i = vec2i((base.x+x)%1536,min(319,base.y+y));
            hi = max(hi,textureLoad(stonesTex,v,0).x);
        }
    }
    return vec4f(hi);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
