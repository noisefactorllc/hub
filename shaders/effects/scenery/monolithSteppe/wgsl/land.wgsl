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

fn hill(p: vec2f) -> f32 {
    var a: f32 = cp(p.y);
    var ridge: f32 = 0.261*cos(0.217*p.x+0.361*sin(a)-1.03);
    var swell: f32 = 0.121*sin(a+0.431*p.x)+0.091*cos(2.0*a-0.131*p.x);
    return ridge+swell-0.061+0.153*min(0.0,p.x*0.337+1.23)+0.137*bell((p.x-2.491)*0.49);
}

fn sun() -> vec3f { return normalize(vec3f(-0.09,0.099,1.0)); }
// Pillars, lintel and the curving line of freestanding stones.
// Each anchor is a world-space foot, height is measured from the turf.
fn anchor(index: i32) -> vec4f {
    if (index==0) { return vec4f(5.99,6.83,3.731,0.69); }
    if (index==1) { return vec4f(4.937,10.073,3.453,0.619); }
    if (index==2) { return vec4f(5.464,8.452,0.793,2.327); }
    if (index==3) { return vec4f(3.891,13.161,2.961,0.459); }
    if (index==4) { return vec4f(3.019,15.87,2.221,0.337); }
    if (index==5) { return vec4f(2.357,18.39,2.731,0.331); }
    if (index==6) { return vec4f(1.677,20.131,2.281,0.291); }
    if (index==7) { return vec4f(1.041,22.373,2.133,0.287); }
    if (index==8) { return vec4f(0.717,23.871,1.671,0.257); }
    if (index==9) { return vec4f(6.831,17.913,2.16,0.411); }
    if (index==10) { return vec4f(3.373,19.691,0.693,0.61); }
    if (index==11) { return vec4f(2.771,10.411,0.237,0.421); }
    if (index==12) { return vec4f(4.331,6.931,0.191,0.337); }
    return vec4f(1.071,16.71,0.297,0.459);
}

// The same strip of earth feeds root placement, contact shadows and
// terrain shading. The soft shadow penumbra widens away from the foot.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(384.0,0.0))/24.0;
    var a: f32 = cp(p.y);
    var wild: f32 = tile(p*0.5,vec2f(64.0,12.0));
    var tufts: f32 = tile(p*1.5+vec2f(0.21*wild),vec2f(192.0,36.0));
    var soil: f32 = tile(p*4.0+vec2f(0.391*tufts),vec2f(512.0,96.0));
    var grit: f32 = tile(p*11.0,vec2f(1024.0,264.0));
    var y: f32 = hill(p)+0.119*(wild-0.51)+0.067*(tufts-0.5)+0.041*(soil-0.5)+0.013*(grit-0.5);
    var lit: f32 = 1.0;
    var freeSoil: f32 = 1.0;
    for (var i: i32 = 0; i<14; i++) {
        if (i==2) { continue; }
        var b: vec4f = anchor(i);
        var r: vec2f = p-b.xy;
        r.y -= 24.0*floor(r.y/24.0+0.75);
        if (abs(r.x)>3.491 || r.y>2.411 || r.y< -17.0) { continue; }
        var dist: f32 = length(vec2f(r.x,0.91*r.y));
        var radius: f32 = 0.917*b.w;
        var gap: f32 = dist-radius;
        var run: f32 = clamp(-r.y,0.0,17.0);
        var sh: f32 = length(r+sun().xz*run)-0.93*radius;
        var s: f32 = 0.093+0.027*run;
        var occlude: f32 = smoothstep(-s,s,sh);
        lit *= mix(1.0,occlude,(1.0-smoothstep(0.611,1.173,(run*sun().y+y-hill(b.xy))/b.z))*(1.0-smoothstep(11.0,17.0,run)));
        freeSoil = min(freeSoil,smoothstep(-0.161,0.83,gap));
        lit *= 0.43+0.57*smoothstep(-0.16,0.43,gap);
        y += 0.061*bell(gap*3.37);
    }
    var track: f32 = abs(p.x-3.719+1.591*cos(a+1.733)+0.31*sin(3.0*a)+0.511*(wild-0.51));
    var meadow: f32 = smoothstep(0.14,0.611,0.519*wild+0.33*tufts+0.211*soil+0.161*grit);
    meadow *= 1.0-0.77*bell(track*1.871);
    return vec4f(y,meadow*freeSoil,lit,0.31*wild+0.391*tufts+0.19*soil+0.11*grit);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
