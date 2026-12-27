// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunrise: f32,
    eruption: f32,
    wind: f32,
    steam: f32,
    frost: f32,
    clarity: f32,
    ripples: f32,
    flurries: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var basinTex: texture_2d<f32>;

fn draw(px: vec2f) -> vec4f {
    var base: vec2i = vec2i(px)*8;
    var hi: vec2f = vec2f(-100.0);
    for (var i: i32 = 0; i <= 8; i++) {
        for (var j: i32 = 0; j <= 8; j++) {
            var s: vec2f = textureLoad(basinTex,min(base+vec2i(i,j),vec2i(1279,1535)),0).xy;
            hi = max(hi,vec2f(max(s.x,s.y),s.x));
        }
    }
    return vec4f(hi,0.0,0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
