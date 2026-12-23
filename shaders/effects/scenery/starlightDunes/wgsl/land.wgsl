// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    milkyway: f32,
    stars: f32,
    airglow: f32,
    ripples: f32,
    moonlight: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;

fn sq(v: f32) -> f32 { return v*v; }
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(vec2i(vec2f(i.x, y0))), hash21(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hash21(vec2i(vec2f(i.x, y1))), hash21(vec2i(vec2f(i.x + 1.0, y1))), u.x),
        u.y
    );
}

fn crest(z: f32) -> f32 {
    var a: f32 = z*(TAU/32.0);
    return -1.743*sin(2.0*a+0.107)-0.471*cos(a-0.21)-0.39*sin(3.0*a+0.257);
}

fn knifeProfileClean(d: f32, wLeft: f32, wRight: f32) -> f32 {
    var isRight: f32 = step(0.0, d);
    var s: f32 = mix(-d / wLeft, d / wRight, isRight);
    var sSmooth: f32 = sqrt(s * s + 0.0025) - 0.05;
    return exp(-sSmooth * sSmooth * 0.44 - sSmooth * 0.64);
}

// Extend each face through the crest at the opposing slope. The lower
// envelope is continuous even where the wind has left a sharp lip.
fn draw(pixel: vec2f) -> vec4f {
    var x: f32 = (pixel.x-256.0)*0.125;
    var z: f32 = pixel.y/12.0;
    var a: f32 = z*(TAU/32.0);
    var center: f32 = crest(z);
    var d: f32 = x-center;
    var rise: f32 = 2.671-0.637*cos(a-0.239)+0.169*cos(2.0*a+0.391);
    var angle: f32 = mix(0.371,0.711,step(0.0,d));
    var h: f32 = rise*exp(-abs(d)*angle/rise-0.019*sq(d));
    var land: f32 = 0.197*sin(a+0.21*x)+0.157*cos(2.0*a-0.083*x);
    var scatter: f32 = noise2Z(vec2f(x*0.39,z*0.21875),7.0);
    var side: f32 = 2.0*step(0.0,d)-1.0;
    var wx: f32 = 0.471*cos(a-0.39*x)+0.239*sin(3.0*a-0.37*x);
    var erg: f32 = 0.0;
    for (var j: i32 = 0; j<4; j++) {
        var f: f32 = f32(j);
        var k: f32 = f*6.819+1.417*side;
        var ridge: f32 = side*(8.713+6.237*f+1.847*sin(a+k)+1.337*cos(2.0*a-1.317*k)+0.611*sin(3.0*a-0.71*k));
        var amp: f32 = 1.37+0.61*sin(a+2.7*k)+0.51*cos(2.0*a+1.69*k);
        var offset: f32 = x+wx-ridge;
        var chain: f32 = amp*knifeProfileClean(offset,3.53,1.47);
        var spur: f32 = (0.71+0.53*scatter)*knifeProfileClean(offset+2.9*sin(2.0*a+k),2.79,1.19);
        erg = max(erg,max(chain,spur));
    }
    var flank: f32 = smoothstep(1.37,5.31,abs(d));
    var pad: f32 = 0.074+0.23*flank;
    var saddle: f32 = max(0.0,pad-abs(h-erg));
    h = max(h,erg)+0.25*saddle*saddle/pad;
    h += land+(0.058+0.41*flank)*(scatter-0.5)+0.141*flank*wx;
    var face: f32 = h+1.103*max(d,0.0);
    var lee: f32 = h-1.103*min(d,0.0);
    return vec4f(face,lee,d,scatter);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
