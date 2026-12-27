// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    foliage: f32,
    daylight: f32,
    steam: f32,
    ripple: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn tile(p: vec2f, count: vec2f) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-count*floor(l/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

// All periods close in both axes. Use a finer, stationary field for
// metal pitting than for the moving clumps of leaves behind the glass.
fn grain(p: vec2f, rate: f32) -> f32 {
    var k: vec2f = vec2f(rate);
    return 0.531*tile(p*k,k)+0.277*tile(p*(2.0*k),2.0*k)+0.133*tile(p*(4.0*k),4.0*k)+0.059*tile(p*(8.0*k),8.0*k);
}
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var st: vec2f = pixel/512.0;
    var a: f32 = grain(st,9.0);
    var b: f32 = grain(st+vec2f(0.036*a),31.0);
    var c: f32 = grain(st+0.0061*vec2f(cos(t),sin(t)),14.0);
    var leaf: f32 = tile(st*174.0,vec2f(174.0));
    return vec4f(a,b,c-0.5+(a-0.5)*0.481+(b-0.5)*0.191+0.211*(leaf-0.5),hashCell(vec2i(floor(pixel))));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
