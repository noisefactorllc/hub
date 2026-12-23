// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    eruption: f32,
    wind: f32,
    charge: f32,
    river: f32,
    shimmer: f32,
    embers: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

// A logarithmic procession of expanding thermals. Store the centre and
// orientation of each billow once before evaluating the density volume.
fn draw(pixel: vec2f) -> vec4f {
    var k: f32 = floor(pixel.x)-8.0;
    var angle: f32 = 2.09439510239*k;
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    var s: f32 = 0.159*exp((k+3.0*fract(uniforms.time))/5.63);
    var y: f32 = s-0.159;
    var width: f32 = 0.061+0.197*smoothstep(0.009,0.203,y)+0.107*smoothstep(0.146,0.587,y);
    if (pixel.y<1.0) { return vec4f(0.144*width*cos(angle),y,0.113*width*sin(angle),1.0/width); }
    var theta: f32 = angle+0.67*sin(phase+7.69*s);
    return vec4f(cos(theta),sin(theta),cos(2.0*theta-phase),sin(2.0*theta-phase));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
