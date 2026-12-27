// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    rain: f32,
    lanterns: f32,
    humidity: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var extentTex: texture_2d<f32>;

// Each channel is a set of leaf indices, stored as exact integers.
// The projected intervals are reused for every pixel of the aisle.
fn draw(px: vec2f) -> vec4f {
    var row: i32 = i32(px.y);
    var channel: i32 = row%5;
    var y: i32 = 3*(row/5)+clamp(channel-1,0,2);
    var ix: i32 = i32(px.x);
    var bits: vec4f = vec4f(0.0);
    for (var j: i32 = 0; j < 4; j++) {
        var word: u32 = 0u;
        for (var k: i32 = 0; k < 24; k++) {
            var b: vec4f = textureLoad(extentTex,vec2i(j*24+k,y),0);
            var span: vec2f = b.xy;
            if (channel > 0 && channel != 3) { span = b.zw; }
            if (f32(ix)+1.001 >= span.x*384.0 && f32(ix)-0.001 <= span.y*384.0) {
                word = word | (1u << u32(k));
            }
        }
        bits[j] = f32(word);
    }
    return bits;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
