// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    glide: f32,
    altitude: f32,
    sunrise: f32,
    mist: f32,
    ripples: f32,
    foliage: f32,
    clouds: f32,
    shimmer: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var ridgeTex: texture_2d<f32>;

fn rowZ(i: f32) -> f32 {
    if (i<1.0) { return 0.00001; }
    if (i<192.0) { return 2.93*exp((i-192.0)*0.014440566262); }
    return 2.93*exp((i-192.0)*0.007220283131);
}

// Bound the unstepped profile on a complete row interval.
fn draw(pixel: vec2f) -> vec4f {
    var index: vec2i = vec2i(pixel);
    var j: i32 = 8*index.y;
    var top: f32 = -100000.0;
    var adjacent: f32 = -100000.0;
    var nearZ: f32 = rowZ(f32(j)*8.0);
    var farZ: f32 = rowZ(f32(j+8)*8.0);
    for (var i: i32 = 0; i<8; i++) {
        var h: vec4f = textureLoad(ridgeTex,vec2i(index.x,j+i),0);
        top = max(top,h.x);
        var other: f32 = h.y;
        adjacent = max(adjacent,other);
    }
    // Conservative ceiling of the angular height in this block and
    // every block behind it, seen from a zero-height origin.
    var ceiling: f32 = 0.0;
    for (var k: i32 = j; k<120; k++) {
        var q: vec4f = textureLoad(ridgeTex,vec2i(index.x,k),0);
        ceiling = max(ceiling,(max(q.x,q.y)+0.251)/q.z);
    }
    farZ = ceiling;
    return vec4f(top,adjacent,nearZ,farZ);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
