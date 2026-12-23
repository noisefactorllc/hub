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
@group(0) @binding(1) var crestTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var col: i32 = i32(pixel.x);
    var block: i32 = i32(pixel.y)*4;
    var h: f32 = -100.0;
    var high: vec4f = vec4f(-100.0);
    for (var i: i32 = 0; i<32; i++) {
        if (i>=block+4) { break; }
        var a: vec4f = textureLoad(crestTex,vec2i(col,i),0);
        h = max(h,max(max(a.x,a.y),max(a.z,a.w)));
        if (i>=block) { high[i-block] = h; }
    }
    return high;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
