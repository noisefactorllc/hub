// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    lavender: f32,
    sunlight: f32,
    breeze: f32,
    haze: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

fn softKey(c: vec3f, th: f32) -> vec3f {
    var l: f32 = max(c.r, max(c.g, c.b));
    return max(c - vec3f(th * 0.78), vec3f(0.0)) * smoothstep(th, th + 0.55, l);
}
fn draw(uv: vec2f) -> vec4f {
    var size: vec2i = vec2i(textureDimensions(worldTex,0));
    var pos: vec2i = vec2i(uv*vec2f(size));
    var threshold: f32 = 0.913-0.171*uniforms.sunlight;
    var light: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<9; i++) {
        var p: vec2i = pos+vec2i(i%3-1,i/3-1)*3;
        light += softKey(textureLoad(worldTex,clamp(p,vec2i(0),size-vec2i(1)),0).rgb,threshold);
    }
    return vec4f(light/9.0,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
