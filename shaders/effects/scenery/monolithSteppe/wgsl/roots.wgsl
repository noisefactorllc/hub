// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunlight: f32,
    clouds: f32,
    wind: f32,
    lichen: f32,
    haze: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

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

fn fbm4Clean(p: vec2f) -> f32 {
    var s: f32 = 0.0;
    var a: f32 = 0.50;
    var q: vec2f = p;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.50;
    }
    return s;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }
fn tile(p: vec2f, count: vec2f) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-count*floor((l+vec2f(0.5))/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor((b+vec2f(0.5))/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn soil(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(clamp(p.x*24.0+383.5,0.0,766.998),fract(p.y/24.0)*576.0-0.5);
    var f: vec2f = fract(q);
    var a: vec2i = vec2i(floor(q));
    a.y = (a.y+576)%576;
    var b: vec2i = vec2i(a.x+1,(a.y+1)%576);
    var u: vec4f = mix(textureLoad(landTex,a,0),textureLoad(landTex,vec2i(b.x,a.y),0),f.x);
    var v: vec4f = mix(textureLoad(landTex,vec2i(a.x,b.y),0),textureLoad(landTex,b,0),f.x);
    return mix(u,v,f.y);
}

// Stagger neighboring stands. Their root, height, illumination and
// wind lean remain attached to the slope when the camera wraps.
fn draw(pixel: vec2f) -> vec4f {
    var id: vec2f = floor(pixel);
    var row: f32 = id.y;
    var z: f32 = (row+0.193+0.617*hashCell(vec2i(vec2f(row,73.0))))/5.0;
    var seed: f32 = hashCell(vec2i(id));
    var x: f32 = (id.x-31.5)*0.5+0.359*(seed-0.5);
    var f: vec4f = soil(vec2f(x,z));
    var key: f32 = hashCell(vec2i(id+vec2f(713.0,123.0)));
    var tall: f32 = sat(0.51*f.w+0.531*f.y+0.291*key-0.11);
    var size: f32 = (0.241+0.389*tall*tall+0.071*key)*smoothstep(0.031,0.621,f.y+0.137*key);
    var t: f32 = wave();
    var gust: f32 = 0.37+0.59*sin(3.0*t+0.713*x-5.0*cp(z))+0.37*cos(2.0*t-0.331*x+9.0*cp(z));
    var lean: f32 = 0.937+0.591*uniforms.wind*gust+0.871*(seed-0.491);
    return vec4f(f.x-0.017,size,f.z,lean);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
