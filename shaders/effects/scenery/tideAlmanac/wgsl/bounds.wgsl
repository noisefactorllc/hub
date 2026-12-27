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
@group(0) @binding(1) var poseTex: texture_2d<f32>;

// Bounds for both directions along the shore. An oblique ray can
// first pass through a corner of the adjacent hexagonal row.
fn draw(pixel: vec2f) -> vec4f {
    var row: i32 = i32(pixel.y);
    var forward: vec2f = vec2f(-97.0);
    var rear: vec2f = vec2f(-97.0);
    for (var j: i32 = 0; j<80; j++) {
        var span: vec2f = vec2f(-97.0);
        for (var i: i32 = 0; i<72; i++) {
            var h: f32 = textureLoad(poseTex,vec2i(i,j),0).x;
            if (h> -1.71) { span.x = max(span.x,f32(i)-34.81); }
            span.y = max(span.y,h+0.071);
        }
        if (j>=row-1) { forward = max(forward,span); }
        if (j<=row+1) { rear = max(rear,span); }
    }
    return vec4f(forward,rear);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
