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
    breath: f32,
    curl: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;

// Cull each moving cluster as a unit. Include the full tilt of every member.
fn draw(pixel: vec2f) -> vec4f {
    var row: i32 = i32(pixel.y)/2;
    var left: i32 = 18;
    if (row>=5) { left = 15; }
    var first: i32 = 26*row;
    var count: i32 = left;
    if (i32(pixel.y)%2==1) { first += left; count = 26-left; }
    var lo: vec3f = vec3f(10000.0);
    var hi: vec3f = vec3f(-10000.0);
    for (var j: i32 = 0; j < count; j++) {
        var i: i32 = first+j;

        var a: vec4f = textureLoad(poseTex,vec2i(0,i),0);
        var b: vec4f = textureLoad(poseTex,vec2i(1,i),0);
        lo = min(lo,min(a.xyz-vec3f(a.w),b.xyz-vec3f(b.w)));
        hi = max(hi,max(a.xyz+vec3f(a.w),b.xyz+vec3f(b.w)));
    }
    if (pixel.x < 1.0) { return vec4f(lo-vec3f(0.002),f32(first)); }
    return vec4f(hi+vec3f(0.002),f32(first+count));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
