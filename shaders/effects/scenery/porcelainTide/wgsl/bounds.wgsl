// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    azure: f32,
    dunes: f32,
    breach: f32,
    lift: f32,
    gilt: f32,
    sunburst: f32,
    spindrift: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;

// Cull each moving cluster as a unit. Include the full tilt of every member.
fn draw(pixel: vec2f) -> vec4f {
    var first: i32 = i32(pixel.y)*12;
    var lo: vec3f = vec3f(10000.0);
    var hi: vec3f = vec3f(-10000.0);
    for (var j: i32 = 0; j < 12; j++) {
        var i: i32 = first+j;
        var p: vec3f = textureLoad(poseTex,vec2i(0,i),0).xyz;
        var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
        var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
        var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
        var r: vec3f = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*w.w;
        lo = min(lo,p-r);
        hi = max(hi,p+r);
    }
    if (pixel.x < 1.0) { return vec4f(lo-vec3f(0.002),f32(first)); }
    return vec4f(hi+vec3f(0.002),f32(first+12));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
