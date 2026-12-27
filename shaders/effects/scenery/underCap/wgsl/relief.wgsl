// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    filaments: f32,
    fluting: f32,
    spread: f32,
    undulation: f32,
    transmission: f32,
    dew: f32,
    veil: f32,
    focus: f32,
    aperture: f32,
    drift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var tissueTex: texture_2d<f32>;

// Adjacent arc samples in a single texel. The radial profile depends
// only on azimuth. The two guard columns close the angular seam.
fn draw(pixel: vec2f) -> vec4f {
    var i: vec2i = vec2i((i32(pixel.x)+1535)%1536,i32(pixel.y));
    var a: vec4f = textureLoad(tissueTex,i,0);
    var b: vec4f = textureLoad(tissueTex,vec2i(i.x,min(i.y+1,255)),0);
    return vec4f(a.x,b.x,a.z,a.w);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
