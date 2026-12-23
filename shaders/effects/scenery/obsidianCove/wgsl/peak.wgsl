// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    surf: f32,
    foam: f32,
    basalt: f32,
    horizonGlow: f32,
    mist: f32,
    exposure: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var tideTex: texture_2d<f32>;

// The shared border belongs to both tiles, including at the wrap.
fn draw(pixel: vec2f) -> vec4f {
    var base: vec2i = vec2i(floor(pixel)*8.0);
    var top: f32 = -1.0;
    for (var y: i32 = 0; y<=8; y++) {
        for (var x: i32 = 0; x<=8; x++) {
            var h: vec2f = textureLoad(tideTex,vec2i(base.x+x,(base.y+y)%576),0).xy;
            top = max(top,max(h.x,h.y));
        }
    }
    return vec4f(top+0.00001,0.0,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
