// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    steam: f32,
    minerals: f32,
    turquoise: f32,
    sunlight: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var basinTex: texture_2d<f32>;

fn vertex(q: vec2i) -> vec2i { return vec2i(clamp(q.x,0,959),q.y%1024); }
fn draw(px: vec2f) -> vec4f {
    var v: vec2i = min(vec2i(px),vec2i(958,1023));
    var a: vec2f = textureLoad(basinTex,v,0).xy;
    var b: vec2f = textureLoad(basinTex,v+vec2i(1,0),0).xy;
    var c: vec2f = textureLoad(basinTex,vertex(v+vec2i(0,1)),0).xy;
    var d: vec2f = textureLoad(basinTex,vertex(v+vec2i(1,1)),0).xy;
    return max(vec4f(a.x,b.x,c.x,d.x),vec4f(a.y,b.y,c.y,d.y));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
