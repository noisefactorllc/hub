// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    heat: f32,
    glaze: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var claySampler: sampler;
@group(0) @binding(2) var clayTex: texture_2d<f32>;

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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn clayAt(p: vec2f) -> vec4f {
    let q = abs(fract(p/9.0)*2.0-vec2f(1.0))*958.999;
    return textureSampleLevel(clayTex,claySampler,(q+vec2f(0.5))/960.0,0.0);
}
// Advect folds through a sheet tangent to the flame front. The first
// channels keep core emission and the hot curling boundary independent.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(256.0,1.0))/252.0;
    var t: f32 = fract(uniforms.time);
    var flow: vec2f = vec2f(p.x*0.619,p.y*0.337-9.0*t);
    var roll: vec4f = clayAt(flow+vec2f(2.37,3.11));
    var drift: vec2f = vec2f(roll.y-0.51,0.51-roll.x);
    var mid: vec4f = clayAt(flow*2.0+0.313*drift+vec2f(0.071,0.317));
    var eddy: vec2f = vec2f(mid.x-0.531,mid.y-0.517);
    var q: vec2f = flow+0.291*drift+0.091*eddy;
    var fringe: vec4f = clayAt(q*4.0);
    var curl: vec2f = 0.361*drift+0.117*eddy+0.019*(fringe.xy-vec2f(0.51));
    var x: f32 = p.x+curl.x+0.093*p.y*sin(1.73*p.y+18.849556*t);
    var pockets: f32 = 0.31*cos(x*31.1+3.41*mid.y+2.391*roll.y);
    var edge: f32 = 0.693-0.477*p.y-3.311*x*x+0.41*curl.y+0.231*pockets;
    var n: f32 = 1.17*roll.x+0.439*mid.x+0.23*mid.y+0.13*fringe.x+0.051*fringe.y;
    var heatMap: f32 = edge+n-1.119;
    var shell: f32 = exp(-37.0*abs(heatMap-0.111));
    var core: f32 = smoothstep(-0.11,0.531,heatMap);
    var border: f32 = sat(1.0-abs(p.x));
    var gate: f32 = smoothstep(0.02,0.31,border)*(1.0-smoothstep(1.53,1.91,p.y));
    return vec4f(heatMap,core*gate,shell*gate,gate);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
