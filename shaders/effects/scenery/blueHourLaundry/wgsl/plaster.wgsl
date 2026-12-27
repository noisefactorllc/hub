// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    lamps: f32,
    wetness: f32,
    twilight: f32,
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

// Store local recession, exposed aggregate, grain and lime density.
// Wrap the lattice corners to preserve continuous derivatives at the seam.
fn limeField(uv: vec2f, steps: f32) -> f32 {
    var i: vec2f = fract(uv)*steps;
    var f: vec2f = fract(i);
    var lo: vec2f = floor(i);
    var hi: vec2f = lo+vec2f(1.0);
    if (hi.x>=steps) { hi.x = 0.0; }
    if (hi.y>=steps) { hi.y = 0.0; }
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(lo)),hashCell(vec2i(vec2f(hi.x,lo.y))),f.x),
               mix(hashCell(vec2i(vec2f(lo.x,hi.y))),hashCell(vec2i(hi)),f.x),f.y);
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = pixel/448.0;
    var a: f32 = limeField(p,8.0);
    var b: f32 = limeField(p.yx+vec2f(a*0.051),18.0);
    var c: f32 = limeField(p+vec2f(0.012*b),42.0);
    var d: f32 = limeField(p+vec2f(0.003*c),97.0);
    var e: f32 = limeField(p,231.0);
    var f: f32 = hashCell(vec2i(floor(pixel)));
    var frost: f32 = 0.31*a+0.29*b+0.169*c+0.12*d+0.067*e+0.044*f;
    var scale: f32 = smoothstep(0.622,0.653,frost);
    var vein: f32 = abs(b+0.22*c+0.13*d+0.046*e-0.715);
    var split: f32 = (1.0-smoothstep(0.001,0.026,vein))*smoothstep(0.47,0.81,a);
    var grit: f32 = 0.41*d+0.36*e+0.23*f;
    var depth: f32 = 0.109*a+0.13*c+0.068*d+0.043*e+0.039*f+scale*(0.246+0.302*grit)+0.18*split;
    return vec4f(depth,scale,grit,frost);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
