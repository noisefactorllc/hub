// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    alpenglow: f32,
    snow: f32,
    clarity: f32,
    ripples: f32,
    mist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

#include "shared/sceneryHash.wgsl"

// Reuse one orientation and centre per stone throughout the moraine.
// The vector length encodes the long axis of the ellipsoid.
fn draw(pixel: vec2f) -> vec4f {
    var cell: vec2f = floor(pixel)-vec2f(48.0,0.0);
    if (cell.y>=44.0) { cell.y -= 44.0; }
    else if (cell.y>=13.0) { cell.y -= 13.0; }
    var a: f32 = nm_scenery_hash(vec2i(round((cell+vec2f(13.7,1.2))*100.0)));
    var b: f32 = nm_scenery_hash(vec2i(round((cell+vec2f(1.21,3.96))*100.0)));
    var c: f32 = nm_scenery_hash(vec2i(round((cell+vec2f(11.52,7.3))*100.0)));
    var axis: vec2f = vec2f(cos(5.5*c),sin(5.5*c))/(0.44+0.64*c);
    return vec4f(a,b,axis);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
