// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    swell: f32,
    sunlight: f32,
    mist: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 7.48245949;

fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x*71+4)*1597334677u) ^ (u32(p.y*83+3)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

const HEX: f32 = 0.72;
const ROW: f32 = 0.62353829;

fn mappedNoise(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    i.x = wrapMod(i.x,period);
    var x1: f32 = wrapMod(i.x+1.0,period);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(vec2i(vec2f(i.x,y0))),hash21(vec2i(vec2f(x1,y0))),u.x),
               mix(hash21(vec2i(vec2f(i.x,y1))),hash21(vec2i(vec2f(x1,y1))),u.x),u.y);
}

// A wrapped corner atlas for the fine, oblique fracture planes.
fn rock(p: vec2f) -> f32 {
    var q: vec2f = p/512.0;
    var a: f32 = mappedNoise(q*42.0,42.0);
    var b: f32 = mappedNoise(q*113.0,113.0);
    return 0.52*a+0.48*b;
}
fn draw(pixel: vec2f) -> vec4f {
    var q: vec2f = floor(pixel);
    return vec4f(rock(q),rock(q+vec2f(1.0,0.0)),rock(q+vec2f(0.0,1.0)),rock(q+vec2f(1.0)));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
