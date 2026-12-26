// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    lamps: f32,
    wetness: f32,
    twilight: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sprigTex: texture_2d<f32>;
@group(0) @binding(2) var binsTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var cell: vec2i = vec2i(floor(pixel));
    var green: u32 = 0u;
    var white: u32 = 0u;
    for (var j: i32 = 0; j < 16; j++) {
        var leaves: vec4f = textureLoad(sprigTex,cell+vec2i(80*j,0),0);
        if (dot(leaves,vec4f(1.0)) > 0.5) { green = green | (1u << u32(j)); }
        if (j < 3) {
            var cloth: vec4f = textureLoad(binsTex,cell+vec2i(80*j,0),0);
            if (dot(cloth,vec4f(1.0)) > 0.5) { white = white | (1u << u32(j)); }
        }
    }
    return vec4f(f32(green),f32(white),0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
