// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    canopy: f32,
    sunbeams: f32,
    leaves: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var floorTex: texture_2d<f32>;

// A bilinear patch of the wooded hillside for each ray step.
fn heightAt(p: vec2i) -> f32 {
    return textureLoad(floorTex,p,0).x;
}
fn draw(pixel: vec2f) -> vec4f {
    var a: vec2i = vec2i(pixel);
    var b: vec2i = vec2i(min(639,a.x+1),(a.y+1)%1024);
    return vec4f(heightAt(a),heightAt(vec2i(b.x,a.y)),heightAt(vec2i(a.x,b.y)),heightAt(b));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
