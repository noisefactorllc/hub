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
@group(0) @binding(1) var blockTex: texture_2d<f32>;

// Include a shared vertex on every border. A ray in one cell can
// safely cross the surrounding ring without skipping a higher slab.
fn draw(px: vec2f) -> vec4f {
    var top: vec4f = vec4f(-100.0);
    for (var i: i32 = -4; i <= 4; i++) {
        for (var j: i32 = -4; j <= 4; j++) {
            var ring: i32 = max(abs(i),abs(j));
            var h: f32 = textureLoad(blockTex,clamp(vec2i(px)+vec2i(i,j),vec2i(0),vec2i(159,191)),0).x;
            if (ring == 0) { top.x = h; }
            if (ring <= 1) { top.y = max(top.y,h); }
            if (ring <= 2) { top.z = max(top.z,h); }
            top.w = max(top.w,h);
        }
    }
    return top;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
