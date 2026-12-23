// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    aurora: f32,
    biolum: f32,
    snow: f32,
    ripples: f32,
    stars: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sq(x: f32) -> f32 { return x * x; }

fn cell(p: vec2f) -> vec2i { return vec2i(floor(p*vec2f(71.0,83.0)+vec2f(4.0,3.0))); }
fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

fn axisX(z: f32) -> f32 {
    var a: f32 = TAU*z/24.0;
    return 0.49*sin(a-0.74)-0.24*cos(2.0*a+0.29);
}
fn kayak() -> vec3f {
    var z: f32 = PERIOD_Z*fract(uniforms.travel);
    var t: f32 = TAU*fract(uniforms.time);
    return vec3f(0.57*axisX(z)+1.44*(uniforms.drift-0.5)+0.12*sin(t),1.584+0.61*(uniforms.altitude-0.5)+0.041*cos(2.0*t),z);
}
fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(mix(hash21(cell(i)), hash21(cell(i + vec2f(1.0, 0.0))), u.x),
               mix(hash21(cell(i + vec2f(0.0, 1.0))), hash21(cell(i + vec2f(1.0, 1.0))), u.x), u.y);
}

// Slanting granite spurs cut into nested snow bowls. Sample the distant
// terrain in camera azimuth and range, storing four elevations per texel.
fn ribs(q: vec2f) -> f32 {
    var a: f32 = 1.0-abs(2.0*noise2(q)-1.0);
    var b: f32 = 1.0-abs(2.0*noise2(q*2.23+vec2f(1.35,1.69))-1.0);
    var c: f32 = 1.0-abs(2.0*noise2(q*4.83-vec2f(7.86,5.12))-1.0);
    return 0.56*a*a+0.29*b*b+0.15*c*c;
}

fn summit(p: vec2f) -> f32 {
    var x: f32 = p.x;
    var z: f32 = p.y;
    // Carve the glacial trough below a distant rounded saddle. Two
    // closer spurs meet the ice from opposite sides at different depths.
    var center: f32 = -1.57+1.23*sin(z*0.099);
    var floorY: f32 = 0.34+0.086*sq(x-center);
    var spur: f32 = x+12.31+0.217*(z-67.0);
    var spurZ: f32 = z-64.0+0.331*x;
    var left: f32 = 13.97-0.43*sqrt(sq(spurZ)+1.8)-0.473*sqrt(sq(spur)+3.7);
    var shelf: f32 = x-18.7-0.31*(z-85.0);
    var shelfZ: f32 = z-78.0-0.44*x;
    var right: f32 = 18.45-0.417*sqrt(sq(shelfZ)+3.93)-0.281*sqrt(sq(shelf)+4.79);
    right -= 0.219*sqrt(sq(shelf+0.54*shelfZ)+2.71);
    var walls: f32 = min(max(left,right),floorY);
    var passZ: f32 = z-104.19+0.17*x;
    var saddle: f32 = 10.51-0.34*sqrt(sq(passZ)+4.0)-0.16*sqrt(sq(x-1.51)+2.73);
    var rock: f32 = max(walls,saddle);
    var slope: f32 = smoothstep(33.0,59.0,z);
    var q: vec2f = vec2f(x*0.131+0.011*z,0.104*z);
    var h: f32 = ribs(q);
    var f: f32 = ribs(q*vec2f(2.01,1.17)+vec2f(0.36*h));
    var height: f32 = max(0.0,rock)*(0.851+0.149*h)+0.756*h+0.67*f;
    var moraine: f32 = smoothstep(51.0,96.0,z)*(1.44+0.81*h);
    return -1.54+slope*(height+moraine);
}

fn draw(pixel: vec2f) -> vec4f {
    var bearing: f32 = (pixel.x/992.0-0.5)*1.92;
    var v: vec2f = vec2f(sin(bearing),cos(bearing));
    var origin: vec2f = vec2f(kayak().x,0.57*cos(TAU*uniforms.travel));
    var dist: f32 = 28.0+2.0*floor(pixel.y);
    return vec4f(summit(origin+v*dist),summit(origin+v*(dist+0.5)),
                summit(origin+v*(dist+1.0)),summit(origin+v*(dist+1.5)));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
