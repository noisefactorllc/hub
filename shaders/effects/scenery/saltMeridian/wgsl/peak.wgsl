// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    fan: f32,
    sunrise: f32,
    luster: f32,
    chop: f32,
    salinity: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var soilTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var start: vec2i = vec2i(pixel)*8;
    var h: f32 = -1.0;
    for (var y: i32 = 0; y<9; y++) {
        for (var x: i32 = 0; x<9; x++) {
            var i: vec2i = min(start+vec2i(x,y),vec2i(639,703));
            h = max(h,textureLoad(soilTex,i,0).x);
        }
    }
    return vec4f(h+0.00001,0.0,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
