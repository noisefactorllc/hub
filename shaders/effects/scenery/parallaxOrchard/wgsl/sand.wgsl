// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunset: f32,
    storm: f32,
    curl: f32,
    ferrous: f32,
    sway: f32,
    charge: f32,
    buoyancy: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }

fn sweep() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn tile(p: vec2f, size: f32) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-floor(l/size)*size;
    var b: vec2f = a+vec2f(1.0);
    b -= floor(b/size)*size;
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}
fn mineral(p: vec2f, size: f32) -> f32 {
    var v: vec2f = vec2f(p*size/42.0);
    return 0.53*tile(v,size)+0.27*tile(v*2.0,size*2.0)+0.139*tile(v*4.0,size*4.0)+0.061*tile(v*8.0,size*8.0);
}

// Height, wind exposure, iron grains and the electrical fault network.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = pixel*42.0/768.0-vec2f(21.0,0.0);
    var t: f32 = sweep();
    var stria: f32 = 6.28318531*fract(p.y/42.0);
    var a: f32 = mineral(p,4.0);
    var q: vec2f = p+vec2f(1.19*a,0.671*a);
    var dune: f32 = sin(p.x*1.34639685+stria*7.0+cos(p.x*1.64559615+stria*3.0)+a*4.17);
    var lift: f32 = tile(q*0.57142857,24.0);
    var path: f32 = abs(mineral(q,13.0)-0.417);
    var crest: f32 = sat(0.531*dune+0.469*lift);
    var wire: f32 = 1.0-smoothstep(0.007,0.031,path);
    var grain: f32 = tile(p*6.0,252.0);
    var height: f32 = (a-0.51)*1.07+dune*0.204+0.237*lift-0.139+0.019*grain;
    var spines: f32 = smoothstep(0.57,0.841,crest)*pow(grain,4.31);
    height += (0.038+0.113*uniforms.ferrous)*spines-0.017*wire;
    return vec4f(height,crest,spines,wire);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
