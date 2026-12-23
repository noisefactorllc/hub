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
@group(0) @binding(1) var profileTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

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

// At a given bearing, every sky ray crosses the same set of folds.
// Cache their elevations and emission once per bearing. The last row
// bounds the mountains in the same coordinates as the eye pass.
fn draw(pixel: vec2f) -> vec4f {
    var ix: i32 = i32(pixel.x);
    var row: i32 = i32(pixel.y);
    if (row==28) {
        var eye: f32 = kayak().y;
        var slope: f32 = -1.0;
        for (var j: i32 = 0; j<48; j++) {
            var h: vec4f = textureLoad(profileTex,vec2i(ix,j),0)-vec4f(eye);
            var dist: vec4f = vec4f(28.0,28.5,29.0,29.5)+vec4f(f32(j)*2.0);
            var grade: vec4f = h/dist;
            slope = max(slope,max(max(grade.x,grade.y),max(grade.z,grade.w)));
        }
        return vec4f(slope+0.00001,0.0,0.0,0.0);
    }
    var a: f32 = (pixel.x/992.0-0.5)*1.92;
    var t: f32 = TAU*fract(uniforms.time);
    var z: f32 = f32(row)/27.0;
    var u: f32 = a+0.058*sin(2.0*t+0.84)+0.037*(1.0-z);
    var w: f32 = u-0.053*z+0.041*sin(z*6.27+t)+0.029*cos(t);
    var kink: f32 = 0.086*tanh(clamp(29.8*(w-0.027),-6.0,6.0))+0.118*w;
    var h: f32 = 0.317+kink+0.014*sin(w*27.0+t)+0.019*sin(t+1.74*z);
    w += 0.009*sin(43.0*w+1.68*z+t)+0.016*sin(w*21.12-t);
    var fine: f32 = noise2(vec2f(w*236.0+1.0*sin(t),0.72*cos(t)+4.93));
    var ribs: f32 = noise2(vec2f(w*73.1+0.86*sin(t),4.31+0.38*cos(t)));
    var amplitude: f32 = 0.33+0.543*fine+0.693*ribs;
    return vec4f(h+(z-0.5)*0.45,amplitude,u+0.186-0.047*sin(t+3.22*z),ribs);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
