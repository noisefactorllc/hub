// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    rift: f32,
    sunHeight: f32,
    dust: f32,
    wind: f32,
    ash: f32,
    unfold: f32,
    upheaval: f32,
    particles: f32,
    focus: f32,
    aperture: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var blockTex: texture_2d<f32>;

// Include a shared vertex on every border. A ray in one cell can
// safely cross the surrounding ring without skipping a higher slab.
fn draw(px: vec2f) -> vec4f {
    var top: vec4f = vec4f(-100.0);
    for (var i: i32 = -2; i <= 2; i++) {
        for (var j: i32 = -2; j <= 2; j++) {
            var ring: i32 = max(abs(i),abs(j));
            var h: f32 = textureLoad(blockTex,clamp(vec2i(px)+vec2i(i,j),vec2i(0),vec2i(95)),0).x;
            if (ring == 0) { top.x = h; }
            if (ring <= 1) { top.y = max(top.y,h); }
            top.z = max(top.z,h);
        }
    }
    return top;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
