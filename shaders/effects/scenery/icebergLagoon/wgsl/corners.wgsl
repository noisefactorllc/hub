// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    icebergs: f32,
    glacierBlue: f32,
    ripples: f32,
    twilight: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var stonesTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var cell: vec2i = vec2i(pixel);
    var x: i32 = (cell.x+1)%1536;
    var y: i32 = min(cell.y+1,319);
    return vec4f(textureLoad(stonesTex,cell,0).x,textureLoad(stonesTex,vec2i(x,cell.y),0).x,
                textureLoad(stonesTex,vec2i(cell.x,y),0).x,textureLoad(stonesTex,vec2i(x,y),0).x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
