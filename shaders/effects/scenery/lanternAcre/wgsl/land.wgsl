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
    draft: f32,
    flame: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

// Hyperbolic map of the hillside. Store the continuous contour index
// across the bank, its local relief and the wet edge in world coordinates.
fn draw(pixel: vec2f) -> vec4f {
    var uv: vec2f = pixel/vec2f(1024.0,640.0);
    var z: f32 = 4.0*(exp(uv.y*3.2)-1.0);
    var x: f32 = (uv.x-0.5)*2.88*(z+3.0);
    var p: vec2f = vec2f(x,z);
    var moss: f32 = noise2(p*vec2f(3.29,5.75));
    var seed: f32 = fbm(p*1.17);
    var swale: f32 = sin(0.847*x+0.397*z+0.43*sin(1.21*x));
    var curl: f32 = 0.94*sin(0.691*x-0.317*z)+0.79*swale;
    var wave: f32 = 0.543*sin(1.097*x+0.066*z+1.591*swale);
    var rise: f32 = x*1.01+0.031*x*x+z-5.4+0.91*curl+0.44*wave+0.67*sin(0.27*z+0.37*x)+0.213*(seed-0.5);
    var band: f32 = (sqrt(max(0.1,10.24+1.52*rise))-3.2)/0.76;
    var edge: f32 = 0.031+0.013*moss+0.016*seed;
    var grass: f32 = 0.067+0.053*seed+0.016*max(0.0,band);
    return vec4f(band,edge,grass,moss);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
