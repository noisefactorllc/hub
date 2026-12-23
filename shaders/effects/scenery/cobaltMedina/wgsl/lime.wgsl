// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    stroll: f32,
    altitude: f32,
    lanterns: f32,
    cobalt: f32,
    wetness: f32,
    twilight: f32,
    foliage: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
fn sat(x: f32) -> f32 { return clamp(x,0.0,1.0); }
fn sq(x: f32) -> f32 { return x*x; }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn hash21(p: vec2i) -> f32 {
    var a: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    a = (a^(a>>16u))*2246822519u;
    a = (a^(a>>13u))*3266489917u;
    return f32(a^(a>>16u))*2.32830643654e-10;
}
// Periodic mineral clumps, chalk flakes, grit and trowel streaks.
fn layer(p: vec2f, repeatN: vec2f) -> f32 {
    var v: vec2f = fract(p)*repeatN;
    var a: vec2f = floor(v);
    var b: vec2f = a + vec2f(1.0);
    b -= step(repeatN,b)*repeatN;
    var f: vec2f = fract(v);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hash21(vec2i(a)),hash21(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hash21(vec2i(vec2f(a.x,b.y))),hash21(vec2i(b)),f.x),f.y);
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = pixel / 768.0;
    var w: f32 = layer(p,vec2f(6.0,8.0));
    var q: vec2f = p+vec2f(0.041*w,0.013*w);
    var a: f32 = layer(q,vec2f(17.0,21.0));
    var b: f32 = layer(q,vec2f(42.0,46.0));
    var c: f32 = layer(p,vec2f(101.0,87.0));
    var d: f32 = layer(q,vec2f(221.0,239.0));
    var e: f32 = hash21(vec2i(floor(pixel)));
    var h: f32 = 0.421*w+0.252*a+0.159*b+0.091*c+0.051*d+0.026*e;
    var chip: f32 = 0.331*b+0.289*c+0.207*d+0.173*e;
    var fine: f32 = 0.43*d+0.57*e;
    var rake: f32 = layer(q+vec2f(0.001*c),vec2f(195.0,11.0));
    return vec4f(h,chip,fine,rake);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
