// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    heat: f32,
    glaze: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var p: vec2i = vec2i(pixel);
    var q: vec2i = min(p+vec2i(1),vec2i(383,1535));
    return vec4f(textureLoad(bedTex,p,0).x,textureLoad(bedTex,vec2i(q.x,p.y),0).x,
                textureLoad(bedTex,vec2i(p.x,q.y),0).x,textureLoad(bedTex,q,0).x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
