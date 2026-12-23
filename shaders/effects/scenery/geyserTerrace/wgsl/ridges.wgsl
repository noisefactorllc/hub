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
@group(0) @binding(1) var blockTex: texture_2d<f32>;

// Separable maxima bound nested squares around each block.
fn draw(px: vec2f) -> vec4f {
    var top: vec4f = vec4f(-100.0);
    for (var i: i32 = -6; i <= 6; i++) {
        var h: f32 = textureLoad(blockTex,vec2i(clamp(i32(px.x)+i,0,119),i32(px.y)),0).x;
        if (i == 0) { top.x = h; }
        if (abs(i) <= 1) { top.y = max(top.y,h); }
        if (abs(i) <= 2) { top.z = max(top.z,h); }
        top.w = max(top.w,h);
    }
    return top;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
