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
@group(0) @binding(1) var floeTex: texture_2d<f32>;

// Enclose adjacent shards together. Keep the last block distinct from
// the smaller stones in the shallows.
fn draw(pixel: vec2f) -> vec4f {
    var row: i32 = i32(pixel.y);
    var first: i32 = row*5;
    var count: i32 = 5;
    if (row>=21) { first = 105+(row-21)*4; count = 4; }
    var low: vec3f = vec3f(200.0);
    var high: vec3f = vec3f(-200.0);
    for (var j: i32 = 0; j<count; j++) {
        var s: vec4f = textureLoad(floeTex,vec2i(0,first+j),0);
        low = min(low,s.xyz-vec3f(s.w));
        high = max(high,s.xyz+vec3f(s.w));
    }
    if (pixel.x<1.0) { return vec4f(0.5*(high+low),f32(first)); }
    return vec4f(0.5*(high-low),f32(first+count));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
