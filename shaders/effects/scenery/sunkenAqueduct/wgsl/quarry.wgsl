// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunlight: f32,
    ripples: f32,
    mist: f32,
    motes: f32,
    focus: f32,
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
    let a = vec2i(l);
    let b = (a+vec2i(1)) % vec2i(count);
    return mix(mix(hashCell(a),hashCell(vec2i(b.x,a.y)),f.x),
               mix(hashCell(vec2i(a.x,b.y)),hashCell(b),f.x),f.y);
}

// Seamless pore, fracture and lime deposits for the entire arcade.
fn draw(pixel: vec2f) -> vec4f {
    var st: vec2f = pixel/768.0;
    var a: f32 = tile(st*8.0,vec2f(8.0));
    var b: f32 = tile(st*vec2f(13.0,23.0),vec2f(13.0,23.0));
    var c: f32 = tile(st*41.0,vec2f(41.0));
    var d: f32 = tile(st*vec2f(79.0,123.0),vec2f(79.0,123.0));
    var e: f32 = tile(st*248.0,vec2f(248.0));
    var f: f32 = tile(st*432.0,vec2f(432.0));
    var v: f32 = 0.41*b+0.31*c+0.18*d+0.1*e;
    var pit: f32 = smoothstep(0.67,0.88,0.29*c+0.34*d+0.37*e);
    var shape: f32 = 0.44*v+0.21*d+0.109*e+0.09*f-0.153*pit;
    return vec4f(shape,0.25*a+0.45*v+0.3*e,0.41*c+0.36*e+0.23*f-0.37*pit,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
