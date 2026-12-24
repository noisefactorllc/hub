// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunlight: f32,
    sunAngle: f32,
    cypress: f32,
    patina: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var lightTex: texture_2d<f32>;
@group(0) @binding(2) var faceTex: texture_2d<f32>;

// The guide is in stone space. Its screen right is along the walk.
const BAY_LENS: f32 = 1.25;
fn nm_gi_size() -> vec2i { return vec2i(textureDimensions(lightTex,0)); }
fn nm_gi_texel(p: vec2i) -> vec4f { return textureLoad(lightTex,p,0); }
fn nm_gi_normal(p: vec2i) -> vec3f { return textureLoad(faceTex,p,0).xyz; }
fn nm_gi_parallel() -> bool { return false; }
fn nm_gi_forward() -> vec3f { return vec3f(-1.0,0.0,0.0); }
fn nm_gi_right() -> vec3f { return vec3f(0.0,0.0,BAY_LENS); }
fn nm_gi_up() -> vec3f { return vec3f(0.0,BAY_LENS,0.0); }
#include "shared/gi.wgsl"

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    let p = vec2i(pos.xy);
    if (FILTER_STEP == 0) { return nm_gi_gather(p,9.0); }
    return nm_gi_filter(p,FILTER_STEP);
}
