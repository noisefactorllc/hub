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
@group(0) @binding(1) var hotTex: texture_2d<f32>;

// Warm film halation, a wide scattering skirt and a horizontal lens streak.
fn hot(p: vec2i, hi: vec2i) -> vec3f {
    return textureLoad(hotTex,clamp(p,vec2i(0),hi),0).rgb;
}

fn draw(pixel: vec2f) -> vec4f {
    var dims: vec2i = vec2i(textureDimensions(hotTex,0));
    var hi: vec2i = dims-vec2i(1);
    var center: vec2i = vec2i(pixel);
    var diffuse: vec3f = vec3f(0.0);
    var flare: vec3f = vec3f(0.0);
    var total: f32 = 0.0;
    for (var j: i32 = -8; j <= 8; j++) {
        for (var i: i32 = -8; i <= 8; i++) {
            var delta: vec2i = vec2i(i,j);
            var w: f32 = 1.0/(1.0+0.24*f32(i*i+j*j));
            diffuse += w*hot(center+delta,hi);
            total += w;
        }
    }
    for (var n: i32 = 1; n <= 30; n++) {
        var dx: vec2i = vec2i(n,0);
        flare += (hot(center+dx,hi)+hot(center-dx,hi))/(1.0+0.006*f32(n*n));
    }
    var light: vec3f = diffuse*vec3f(0.141,0.083,0.041)/total+flare*vec3f(0.0019,0.0014,0.00086);
    return vec4f(light,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
