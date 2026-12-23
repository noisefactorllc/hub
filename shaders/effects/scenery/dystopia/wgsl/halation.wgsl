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
@group(0) @binding(1) var sceneTex: texture_2d<f32>;

// Only transmitted light reaches the lens. Prefilter it before diffusion.
fn draw(uv: vec2f) -> vec4f {
    var dims: vec2i = vec2i(textureDimensions(sceneTex,0));
    var pos: vec2f = uv*vec2f(dims);
    var sum: vec3f = vec3f(0.0);
    for (var j: i32 = -4; j <= 3; j++) {
        for (var i: i32 = -4; i <= 3; i++) {
            var q: vec2f = pos+vec2f(0.5)+vec2f(f32(i),f32(j));
            var c: vec3f = textureLoad(sceneTex,clamp(vec2i(q),vec2i(0),dims-vec2i(1)),0).rgb;
            var energy: f32 = dot(c,vec3f(0.33,0.52,0.15));
            sum += c*smoothstep(0.48,3.5,energy);
        }
    }
    return vec4f(sum/64.0,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
