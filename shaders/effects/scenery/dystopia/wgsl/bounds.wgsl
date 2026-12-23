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

// Each row encloses one group of moving solids. The inverse basis has
// determinant one, so its cofactors give exact extents even for leaning walls.
fn draw(pixel: vec2f) -> vec4f {
    var groupId: i32 = i32(pixel.y);
    var first: i32 = groupId*10;
    var count: i32 = 9;
    if (groupId == 0 || groupId == 5 || groupId == 6) { count = 10; }
    if (groupId == 7) { count = 8; }
    if (groupId == 1 || (groupId >= 8 && groupId < 12)) { count = 7; }
    var lo: vec3f = vec3f(500.0);
    var hi: vec3f = vec3f(-500.0);
    for (var j: i32 = 0; j < count; j++) {
        var i: i32 = first+j;
        var center: vec3f = textureLoad(blockTex,vec2i(0,i),0).xyz;
        var u: vec4f = textureLoad(blockTex,vec2i(1,i),0);
        var v: vec4f = textureLoad(blockTex,vec2i(2,i),0);
        var w: vec4f = textureLoad(blockTex,vec2i(3,i),0);
        var extent: vec3f = abs(cross(v.xyz,w.xyz))*u.w+abs(cross(w.xyz,u.xyz))*v.w+abs(cross(u.xyz,v.xyz))*w.w;
        lo = min(lo,center-extent);
        hi = max(hi,center+extent);
    }
    if (pixel.x < 1.0) { return vec4f(lo-vec3f(0.002),f32(first)); }
    return vec4f(hi+vec3f(0.002),f32(first+count));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
