// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    sunlight: f32,
    ripples: f32,
    wind: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var lightTex: texture_2d<f32>;
@group(0) @binding(2) var faceTex: texture_2d<f32>;

// The guide stands still in the court and looks along the water.
// The right half of the light is for faces that are too narrow for the guide.
// There all stone of the banks receives light as a riser does, and all stone of
// the quay as the side of a step does.
var<private> narrow: bool = false;
var<private> receiver: vec2i = vec2i(-1);
fn nm_gi_size() -> vec2i { return vec2i(textureDimensions(faceTex,0)); }
fn nm_gi_texel(p: vec2i) -> vec4f {
    var q: vec2i = p;
    if (narrow) { q.x += vec2i(textureDimensions(lightTex,0)).x-vec2i(textureDimensions(faceTex,0)).x; }
    return textureLoad(lightTex,q,0);
}
fn nm_gi_normal(p: vec2i) -> vec3f {
    let face: vec4f = textureLoad(faceTex,p,0);
    if (narrow && (receiver.x<0 || (p.x==receiver.x && p.y==receiver.y))) {
        if (face.w>0.5) { return vec3f(select(-1.0,1.0,2*p.x<nm_gi_size().x),0.0,0.0); }
        return vec3f(0.0,0.0,-1.0);
    }
    return face.xyz;
}
fn nm_gi_parallel() -> bool { return false; }
fn nm_gi_forward() -> vec3f { return vec3f(0.0,-0.358368,0.93358); }
fn nm_gi_right() -> vec3f { return vec3f(1.25,0.0,0.0); }
fn nm_gi_up() -> vec3f { return vec3f(0.0,1.026938,0.394205); }
#include "shared/gi.wgsl"

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f {
    var p: vec2i = vec2i(pos.xy);
    if (p.x>=nm_gi_size().x) {
        p.x -= nm_gi_size().x;
        narrow = true;
    }
    if (FILTER_STEP == 0) {
        receiver = p;
        return nm_gi_gather(p,50.0);
    }
    return nm_gi_filter(p,FILTER_STEP);
}
