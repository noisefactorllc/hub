// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    curl: f32,
    pulse: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var waveTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var a: vec2i = vec2i(pixel);
    var b: vec2i = min(a+vec2i(1),vec2i(textureDimensions(waveTex,0))-vec2i(1));
    return vec4f(textureLoad(waveTex,a,0).x,textureLoad(waveTex,vec2i(b.x,a.y),0).x,textureLoad(waveTex,vec2i(a.x,b.y),0).x,textureLoad(waveTex,b,0).x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
