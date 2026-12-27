// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    surge: f32,
    altitude: f32,
    sunrays: f32,
    kelpGlow: f32,
    clarity: f32,
    school: f32,
    plankton: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
const SURF_Y: f32 = 9.4;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }
fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}
fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(
        mix(hash21(vec2i(i)), hash21(vec2i(i + vec2f(1.0, 0.0))), u.x),
        mix(hash21(vec2i(i + vec2f(0.0, 1.0))), hash21(vec2i(i + vec2f(1.0, 1.0))), u.x),
        u.y
    );
}

// Seamless integer-periodic Y noise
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

fn phase() -> f32 { return TAU*fract(uniforms.time); }
fn shiftZ() -> f32 { return PERIOD_Z*fract(uniforms.travel); }
fn reefCenterX(z: f32) -> f32 {
    var a: f32 = z*0.2617993878;
    return 0.67*sin(a)-0.391*cos(2.0*a+0.5)+0.11*sin(3.0*a);
}
// Each school turns as a unit while its members swim at different
// phases. Store an actual heading so a fish can bank across the eye.
fn draw(pixel: vec2f) -> vec4f {
    var i: f32 = floor(pixel.x);
    var a: f32 = hash21(vec2i(vec2f(i,91.0)));
    var b: f32 = hash21(vec2i(vec2f(i,199.0)));
    var c: f32 = hash21(vec2i(vec2f(i,109.0)));
    var d: f32 = hash21(vec2i(vec2f(i,43.0)));
    var t: f32 = phase();
    var band: f32 = floor(i/48.0);
    var signX: f32 = 1.0-2.0*band;
    var turn: f32 = signX*t+3.17*band+0.43+3.917*(a-0.5);
    var x: f32 = 2.83*sin(turn)+1.31*(c-0.5);
    var y: f32 = 2.53+0.57*band+0.53*sin(turn+2.61)+1.17*(b-0.5)+0.21*cos(t*2.0+TAU*c);
    var z: f32 = 6.93+1.313*band-1.91*cos(turn)+2.31*(d-0.5);
    if (pixel.y<1.0) {
        var lengthX: f32 = (0.119+0.129*hash21(vec2i(vec2f(i,177.0))))*(0.77+0.33*uniforms.school);
        return vec4f(x,y,z,lengthX);
    }
    var heading: vec3f = vec3f(2.83*cos(turn),0.53*cos(turn+2.61),1.91*sin(turn))*signX;
    heading.y -= 0.42*sin(t*2.0+TAU*c);
    return vec4f(normalize(heading),sin(15.0*t+31.73*i));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
