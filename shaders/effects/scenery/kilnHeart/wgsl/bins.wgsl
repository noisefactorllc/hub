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
    incline: f32,
    lift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var boundsTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var groupId: i32 = i32(pixel.x)/64;
    var viewId: i32 = i32(pixel.y)/48;
    var tile: vec2f = floor(pixel)-vec2f(64.0*f32(groupId),48.0*f32(viewId));
    var lo: vec2f = tile/vec2f(32.0,24.0)-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0/32.0,1.0/24.0);
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane<4; lane++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<20; j++) {
            var id: i32 = 80*groupId+20*lane+j;
            var clipBox: vec4f = textureLoad(boundsTex,vec2i(viewId,id),0);
            var reach: vec2f = min(hi-clipBox.xy,clipBox.zw-lo);
            if (min(reach.x,reach.y)>=0.0) { bits = bits | (1u<<u32(j)); }
        }
        words[lane] = f32(bits);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
