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
    heave: f32,
    wash: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var spanTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var tile: vec2f = vec2f(64.0,72.0);
    var block: vec2f = floor(pixel/tile);
    var face: i32 = i32(block.x)+3*i32(block.y);
    var lo: vec2f = (floor(pixel)-block*tile)*2.0/tile-vec2f(1.0);
    var hi: vec2f = lo+vec2f(2.0)/tile;
    var mask: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i<4; i++) {
        var word: u32 = 0u;
        for (var j: i32 = 0; j<20; j++) {
            var arc: vec4f = textureLoad(spanTex,vec2i(i*20+j,face),0);
            if (hi.x>=arc.x && hi.y>=arc.y && lo.x<=arc.z && lo.y<=arc.w) {
                word = word | (1u<<u32(j));
            }
        }
        mask[i] = f32(word);
    }
    return mask;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
