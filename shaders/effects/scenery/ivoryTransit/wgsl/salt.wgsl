// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sundial: f32,
    moon: f32,
    brine: f32,
    polish: f32,
    encounter: f32,
    exposureLevel: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}


// Closed drainage basins of salt. The lattice wraps on both axes
// so a track-length translation samples the same fault network.
fn fold(k: vec2f, period: f32) -> vec2f {
    return k-period*floor(k/period);
}
fn mineral(uv: vec2f, period: f32) -> f32 {
    var p: vec2f = uv*period;
    var f: vec2f = fract(p);
    var c: vec2f = floor(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    var a: f32 = hashCell(vec2i(fold(c,period)));
    var b: f32 = hashCell(vec2i(fold(c+vec2f(1.0,0.0),period)));
    var d: f32 = hashCell(vec2i(fold(c+vec2f(0.0,1.0),period)));
    var e: f32 = hashCell(vec2i(fold(c+vec2f(1.0),period)));
    return mix(mix(a,b,f.x),mix(d,e,f.x),f.y);
}
fn draw(pixel: vec2f) -> vec4f {
    var q: vec2f = (pixel-vec2f(0.5))/576.0;
    var uv: vec2f = q+vec2f(0.388,0.254);
    var warp: f32 = mineral(uv,24.0)-0.5;
    var v: vec2f = uv+vec2f(0.021,-0.016)*warp;
    var coarse: f32 = mineral(v,9.0);
    var rim: f32 = mineral(v,32.0);
    var fine: f32 = mineral(v,121.0);
    var grit: f32 = mineral(v,281.0);
    var tide: f32 = 0.72*coarse+0.223*rim+0.087*fine+0.04*grit;
    var crest: f32 = smoothstep(0.627,0.691,tide);
    var step1: f32 = smoothstep(0.704,0.741,tide);
    var step2: f32 = smoothstep(0.797,0.816,tide);
    var crust: f32 = crest*(0.117+0.076*fine+0.04*grit)+0.061*step1+0.058*step2;
    return vec4f(crust,tide,fine,grit);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
