// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    surf: f32,
    sheen: f32,
    twilight: f32,
    incandescence: f32,
    steam: f32,
    ejecta: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var benchTex: texture_2d<f32>;

// Keep the bilinear patch together for a single fetch per ray cell.
fn draw(pixel: vec2f) -> vec4f {
    var a: vec2i = vec2i(pixel);
    var b: vec2i = (a+vec2i(1))%vec2i(768,960);
    return vec4f(textureLoad(benchTex,a,0).x,textureLoad(benchTex,vec2i(b.x,a.y),0).x,
                textureLoad(benchTex,vec2i(a.x,b.y),0).x,textureLoad(benchTex,b,0).x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
