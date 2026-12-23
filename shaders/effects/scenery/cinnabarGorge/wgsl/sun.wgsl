// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    sunbeam: f32,
    bounce: f32,
    strata: f32,
    dust: f32,
    shadows: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var wallTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
fn sat(x: f32) -> f32 { return clamp(x,0.0,1.0); }
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2Z(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    return mix(mix(hashCell(vec2i(vec2f(i.x,y0))),hashCell(vec2i(vec2f(i.x+1.0,y0))),u.x),
               mix(hashCell(vec2i(vec2f(i.x,y1))),hashCell(vec2i(vec2f(i.x+1.0,y1))),u.x),u.y);
}


fn wallAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(wallTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(wallTex,i,0),textureLoad(wallTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(wallTex,i+vec2i(0,1),0),textureLoad(wallTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn sides(y: f32, z: f32) -> vec4f {
    var uv: vec2f = vec2f((y+0.75)*32.0+0.5,fract(z/PERIOD_Z)*1152.0+1.0);
    return wallAt(uv/vec2f(352.0,1154.0));
}
fn slope() -> vec2f { return vec2f(-0.191,0.11); }

// In sun coordinates each wall clips one side of a horizontal interval.
// The surviving interval casts the same moving edge on dust, fins and sand.
fn draw(pixel: vec2f) -> vec4f {
    var y: f32 = (pixel.x-0.5)/12.0-0.5;
    var z: f32 = (pixel.y-1.0)/24.0;
    var sw: vec2f = slope();
    var lo: f32 = -7.0;
    var hi: f32 = 7.0;
    var indirect: f32 = 0.0;
    var narrow: f32 = 7.0;
    for (var i: i32 = 0; i<126; i++) {
        var h: f32 = y+0.043+0.081*f32(i);
        if (h>8.37) { break; }
        var range: vec2f = sides(h,z+h*sw.y).xy-vec2f(h*sw.x);
        lo = max(lo,range.x);
        hi = min(hi,range.y);
        narrow = min(narrow,range.y-range.x);
        indirect += sat(0.51+0.67*(hi-lo));
    }
    return vec4f(lo,hi,indirect*0.0081,clamp(narrow,0.0,3.0));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
