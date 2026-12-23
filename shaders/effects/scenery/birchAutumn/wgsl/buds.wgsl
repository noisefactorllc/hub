// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    canopy: f32,
    sunbeams: f32,
    leaves: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 32.0;

// The whole cell a value belongs to.
fn cellOf(p: vec2f) -> vec2i { return vec2i(floor(p*vec2f(71.0,83.0)+vec2f(4.0,3.0))); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

fn trail(z: f32) -> f32 {
    var a: f32 = z*TAU/PERIOD_Z;
    return 1.66*sin(a-0.16)-0.691*cos(2.0*a+0.62)+0.236*cos(3.0*a+0.74);
}
fn walker() -> vec3f {
    var z: f32 = PERIOD_Z*fract(uniforms.travel);
    var t: f32 = TAU*fract(uniforms.time);
    var x: f32 = trail(z)+1.18*(uniforms.drift-0.5)+0.045*sin(2.0*t);
    return vec3f(x,1.371+0.051*cos(3.0*t)+0.67*(uniforms.altitude-0.5),z);
}
// Precompute the four lattice corners used by each patch of crown.
// The atlas spans the visible grove and wraps on the flight period.
fn draw(pixel: vec2f) -> vec4f {
    var x: f32 = floor(pixel.x)-160.0+floor(walker().x);
    var y: f32 = floor(pixel.y);
    var y1: f32 = y+1.0;
    if (y1>=288.0) { y1 = 0.0; }
    return vec4f(hash21(cellOf(vec2f(x,y))),hash21(cellOf(vec2f(x+1.0,y))),
                hash21(cellOf(vec2f(x,y1))),hash21(cellOf(vec2f(x+1.0,y1))));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
