// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    spray: f32,
    daylight: f32,
    caustics: f32,
    breakers: f32,
    cloudsHigh: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Match the corner hashes in both axes of the repeating reef bed.
fn periodic(p: vec2f, n: f32) -> f32 {
    var period: vec2f = vec2f(n,floor(0.66666667*n+0.5));
    var q: vec2f = p*period/vec2f(12.0,8.0);
    var cell: vec2f = floor(q);
    var lo: vec2f = cell-period*floor(cell/period);
    var hi: vec2f = lo+vec2f(1.0);
    hi -= period*floor(hi/period);
    var f: vec2f = fract(q);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(lo)),hashCell(vec2i(vec2f(hi.x,lo.y))),f.x),
               mix(hashCell(vec2i(vec2f(lo.x,hi.y))),hashCell(vec2i(hi)),f.x),f.y);
}

// Adjacent volume slices share one lookup. The other channels hold
// seamless low and high frequency erosion for the sunward rims.
fn draw(pixel: vec2f) -> vec4f {
    var i: vec2f = floor(pixel);
    var j: vec2f = fract((i+vec2f(37.0,131.0))/512.0)*512.0;
    var p: vec2f = i*vec2f(12.0,8.0)/512.0;
    var low: f32 = 0.57*periodic(p,19.0)+0.277*periodic(p,41.0)+0.153*periodic(p,83.0);
    var high: f32 = 0.48*periodic(p,91.0)+0.31*periodic(p,157.0)+0.21*periodic(p,341.0);
    return vec4f(hashCell(vec2i(i)),hashCell(vec2i(j)),low,high);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
