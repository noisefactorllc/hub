// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    swell: f32,
    sunlight: f32,
    mist: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;

fn swellMode(p: vec2f, k: vec2f, h: f32, phase: f32, sharp: f32) -> vec3f {
    var a: f32 = dot(p,k)+phase;
    var s: f32 = sin(a);
    return vec3f(s+sharp*(s*s-0.5),cos(a)*(1.0+2.0*sharp*s)*k)*h;
}
// Lock height and optical gradient together. The last modes represent
// reflected waves returning from the jagged intertidal shelf.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(320.0,96.0))/48.0;
    var t: f32 = TAU*fract(uniforms.time);
    var h: vec3f = swellMode(p,vec2f(0.19,1.86),0.071,t,0.19);
    h += swellMode(p,vec2f(-0.87,3.08),0.039,2.0*t+0.87,0.17);
    h += swellMode(p,vec2f(1.73,4.91),0.026,3.0*t+1.39,0.14);
    h += swellMode(p,vec2f(-3.11,6.94),0.013,4.0*t-0.32,0.19);
    h += swellMode(p,vec2f(-6.44,-3.78),0.008,3.0*t+0.91,0.19);
    h += swellMode(p,vec2f(5.1,11.32),0.007,5.0*t+0.59,0.12);
    h += swellMode(p,vec2f(6.6,-13.57),0.005,5.0*t-0.12,0.11);
    h += swellMode(p,vec2f(16.13,19.76),0.003,6.0*t+2.33,0.11);
    h += swellMode(p,vec2f(12.34,29.37),0.0018,7.0*t+3.61,0.12);
    h += swellMode(p,vec2f(-23.23,35.71),0.0011,8.0*t-1.91,0.09);
    h *= 0.31+0.51*uniforms.swell;
    return vec4f(h,length(h.yz));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
