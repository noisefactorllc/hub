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

// Wave packets propagate in opposite directions across the channel.
// Their analytic derivatives give the optical slope at each intersection.
fn mode(q: vec2f, count: vec2f, phase: f32, a: f32) -> vec3f {
    var k: vec2f = count*TAU/24.0;
    var w: f32 = dot(q,k)+phase;
    return vec3f(sin(w),k*cos(w))*a;
}
fn draw(pixel: vec2f) -> vec4f {
    var q: vec2f = (pixel-vec2f(256.0,0.0))*vec2f(0.046875,0.03125);
    var t: f32 = TAU*fract(uniforms.time);
    var w: vec3f = mode(q,vec2f(-4.0,11.0),2.0*t,0.013);
    w += mode(q,vec2f(2.0,19.0),-2.0*t+1.34,0.0076);
    w += mode(q,vec2f(7.0,33.0),3.0*t-1.19,0.0046);
    w += mode(q,vec2f(-11.0,58.0),-4.0*t+4.36,0.0023);
    w += mode(q,vec2f(41.0,69.0),-5.0*t+2.85,0.0013);
    w += mode(q,vec2f(-19.0,119.0),7.0*t-0.72,0.0011);
    w += mode(q,vec2f(58.0,157.0),-6.0*t+0.51,0.00051);
    w += mode(q,vec2f(81.0,205.0),8.0*t,0.00034);
    return vec4f(w*(0.155+0.54*uniforms.ripples),length(w.yz));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
