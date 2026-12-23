// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    lanterns: f32,
    sunbeams: f32,
    brass: f32,
    incense: f32,
    glaze: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var gridTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var tile: vec2i = vec2i(pixel);
    var bits: u32 = 0u;
    for (var k: i32 = 0; k<24; k++) {
        var mask: vec4f = textureLoad(gridTex,tile+vec2i(64*k,0),0);
        if (dot(mask,vec4f(1.0))>0.5) { bits = bits | (1u<<u32(k)); }
    }
    return vec4f(f32(bits),0.0,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
