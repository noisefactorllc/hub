// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    rapids: f32,
    maple: f32,
    mist: f32,
    sunbeams: f32,
    leaves: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

// Reuse one orientation and centre per stone throughout the gorge.
// The vector length encodes the long axis of the ellipsoid.
fn draw(pixel: vec2f) -> vec4f {
    var cell: vec2f = floor(pixel)-vec2f(48.0,0.0);
    if (cell.y>=44.0) { cell.y -= 44.0; }
    else if (cell.y>=13.0) { cell.y -= 13.0; }
    var a: f32 = hash21(vec2i(floor((cell+vec2f(13.7,1.2))*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
    var b: f32 = hash21(vec2i(floor((cell+vec2f(1.21,3.96))*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
    var c: f32 = hash21(vec2i(floor((cell+vec2f(11.52,7.3))*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
    var axis: vec2f = vec2f(cos(5.5*c),sin(5.5*c))/(0.44+0.64*c);
    return vec4f(a,b,axis);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
