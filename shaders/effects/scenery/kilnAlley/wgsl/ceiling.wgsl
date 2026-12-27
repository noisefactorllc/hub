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
@group(0) @binding(1) var blockTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var lo: vec2i = vec2i(pixel)*8;
    var top: f32 = -11.0;
    for (var j: i32 = 0; j<64; j++) {
        var h: vec4f = textureLoad(blockTex,lo+vec2i(j%8,j/8),0);
        top = max(top,max(max(h.x,h.y),max(h.z,h.w)));
    }
    return vec4f(top+0.0001);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
