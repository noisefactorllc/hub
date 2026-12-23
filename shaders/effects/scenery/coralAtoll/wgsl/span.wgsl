// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    caustics: f32,
    coral: f32,
    clarity: f32,
    surface: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var boxTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var box: vec4f = textureLoad(boxTex,vec2i(0,i32(pixel.y)),0);
    for (var j: i32 = 1; j<12; j++) {
        var arm: vec4f = textureLoad(boxTex,vec2i(j,i32(pixel.y)),0);
        box = vec4f(min(box.xy,arm.xy),max(box.zw,arm.zw));
    }
    return box;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
