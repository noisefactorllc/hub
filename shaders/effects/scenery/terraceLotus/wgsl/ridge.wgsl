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
@group(0) @binding(1) var landTex: texture_2d<f32>;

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
    var nearZ: f32 = rowZ(f32(j)*1.0);
    var farZ: f32 = rowZ(f32(j+8)*1.0);
    for (var i: i32 = 0; i<9; i++) {
        var h: vec4f = textureLoad(landTex,vec2i(index.x,j+i),0);
        top = max(top,h.x);
        var other: f32 = textureLoad(landTex,vec2i(min(index.x+1,1279),j+i),0).x;
        adjacent = max(adjacent,other);
    }
    return vec4f(top,adjacent,nearZ,farZ);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
