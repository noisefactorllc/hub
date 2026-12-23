// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    aurora: f32,
    lichen: f32,
    foliage: f32,
    ripples: f32,
    stars: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var stemsTex: texture_2d<f32>;

// Min/max of all possible stems at each depth plane, including
// the horizontal neighbours reached by the longest bent sedges.
fn reachOf(a: vec2i, way: vec2i) -> vec2f {
    var lo: f32 = 100.0;
    var hi: f32 = -9.0;
    for (var i: i32 = -3; i<=3; i++) {
        var q: vec2i = clamp(a+i*way,vec2i(0),vec2i(511));
        var f: vec4f = textureLoad(stemsTex,q,0);
        if (f.x<0.0) { continue; }
        var h: f32 = 0.013+0.023*f.z;
        if (f.w>2.5) { h = 0.019+0.073*f.z*f.z; }
        lo = min(lo,f.x);
        hi = max(hi,f.x+h);
    }
    return vec2f(lo,hi);
}

// Min/max of all possible stems at each depth plane, including
// the horizontal neighbours reached by the longest bent sedges.
fn draw(pixel: vec2f) -> vec4f {
    var a: vec2i = vec2i(pixel);
    return vec4f(reachOf(a,vec2i(1,0)),reachOf(a,vec2i(0,1)));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
