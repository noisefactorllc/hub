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
    spread: f32,
    twist: f32,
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

fn heightAt(p: vec2f, t: f32) -> f32 {
    var slope: f32 = fbm(p*0.32);
    var cut: f32 = abs(p.x-1.37*sin(0.31*p.y+0.4));
    var bank: f32 = smoothstep(0.67,4.6,cut+0.67*(slope-0.5));
    var field: f32 = fbm(p*1.07+vec2f(3.79));

    var pad: f32 = fbm(p*3.17+vec2f(1.73*field));
    var bed: f32 = 0.82*bank*(0.21+1.49*sq(slope))+0.67*(field-0.51);
    var lump: f32 = smoothstep(0.43,0.84,pad);
    var rise: f32 = 0.47*exp(-0.49*sq(p.x+2.7)-0.23*sq(p.y-3.4));
    var ridge: f32 = 0.67*exp(-sq(p.y-3.1)*2.1-sq(p.x+1.17)*0.72);
    var stone: f32 = 0.71*exp(-sq(p.y-1.82)*5.7-sq(p.x+1.83)*3.3);
    return ridge+stone+(bed+0.223*lump)*smoothstep(0.49,2.31,length(p))+rise;
}

fn draw(pixel: vec2f) -> vec4f {
    // Share the elevation field between tracing, shading and contact tests.
    var p: vec2f = (pixel-vec2f(320.0,86.0))*0.084;
    var t: f32 = fract(uniforms.time)*6.28318530718;
    var h: f32 = heightAt(p,t);
    var wideP: vec2f = (pixel-vec2f(320.0,256.0))*0.34+vec2f(0.0,9.0);
    return vec4f(h,heightAt(wideP,t),0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
