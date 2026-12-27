// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    flight: f32,
    wingbeat: f32,
    silkTint: f32,
    lanterns: f32,
    mist: f32,
    ripples: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var soilTex: texture_2d<f32>;

// Include the shared corner samples on the far edges of each tile.
fn draw(pixel: vec2f) -> vec4f {
    var base: vec2i = vec2i(floor(pixel)*8.0);
    var top: f32 = 0.0;
    for (var y: i32 = 0; y<=8; y++) {
        for (var x: i32 = 0; x<=8; x++) {
            var cell: vec2i = min(base+vec2i(x,y),vec2i(767,767));
            top = max(top,textureLoad(soilTex,cell,0).x);
        }
    }
    return vec4f(top+0.00001,0.0,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
