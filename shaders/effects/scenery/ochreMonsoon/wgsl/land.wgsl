// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    shutter: f32,
    lamps: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Accumulate periodic grains and exact slopes for the trowelled adobe.
fn mineral(p: vec2f, rate: f32) -> vec3f {
    var g: vec2f = fract(p)*rate;
    var i: vec2f = floor(g);
    var j: vec2f = i+vec2f(1.0);
    j -= rate*floor(j/rate);
    var f: vec2f = fract(g);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var slope: vec2f = 6.0*f*(vec2f(1.0)-f)*rate;
    var a: f32 = hashCell(vec2i(i));
    var b: f32 = hashCell(vec2i(vec2f(j.x,i.y)));
    var c: f32 = hashCell(vec2i(vec2f(i.x,j.y)));
    var d: f32 = hashCell(vec2i(j));
    var x: f32 = mix(a,b,u.x);
    var y: f32 = mix(c,d,u.x);
    return vec3f(mix(x,y,u.y),slope.x*mix(b-a,d-c,u.y),slope.y*(y-x));
}
fn draw(pixel: vec2f) -> vec4f {
    var uv: vec2f = floor(pixel)/512.0;
    var f: vec3f = 0.499*mineral(uv,23.0)+0.263*mineral(uv+vec2f(0.37),47.0);
    f += 0.137*mineral(uv+vec2f(0.51),97.0)+0.071*mineral(uv+vec2f(0.73),197.0);
    f += 0.03*mineral(uv+vec2f(0.62),389.0);
    return vec4f(f.x,f.yz*0.0169,hashCell(vec2i(pixel)));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
