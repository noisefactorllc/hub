// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    inclination: f32,
    bank: f32,
    eclipse: f32,
    shear: f32,
    ice: f32,
    debris: f32,
    focus: f32,
    corona: f32,
    halo: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var flowTex: texture_2d<f32>;

fn cell(pos: vec2i) -> vec4f {
    return textureLoad(flowTex,pos & vec2i(511,127),0);
}

fn velocity(p: vec2f) -> vec2f {
    var q: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    return mix(mix(cell(q).xy,cell(q+vec2i(1,0)).xy,f.x),
               mix(cell(q+vec2i(0,1)).xy,cell(q+vec2i(1,1)).xy,f.x),f.y);
}

// Semi-Lagrangian velocity advection with midpoint backtracing and a
// small explicit viscosity. Pressure uses the preceding step as a guess.
fn draw(pixel: vec2f) -> vec4f {
    var q: vec2i = vec2i(pixel);
    var c: vec4f = cell(q);
    var l: vec4f = cell(q-vec2i(1,0));
    var r: vec4f = cell(q+vec2i(1,0));
    var b: vec4f = cell(q-vec2i(0,1));
    var t: vec4f = cell(q+vec2i(0,1));

    var departure: vec2f = vec2f(q)-velocity(vec2f(q)-0.5*c.xy);
    var diffusion: vec2f = l.xy+r.xy+b.xy+t.xy-4.0*c.xy;
    return vec4f(velocity(departure)+0.045*diffusion,0.0,c.w);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
