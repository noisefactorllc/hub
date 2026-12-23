// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    eruption: f32,
    wind: f32,
    charge: f32,
    river: f32,
    shimmer: f32,
    embers: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// A continuous row of ascending smoke wraps the turbulent vertical
// coordinate. Store neighboring slices side by side in the channels.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = floor(pixel);
    var value: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i<4; i++) {
        var q: vec2f = p+vec2f(17.0,7.0)*f32(i);
        q -= floor(q/vec2f(128.0,16.0))*vec2f(128.0,16.0);
        value[i] = hashCell(vec2i(q));
    }
    return value;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
