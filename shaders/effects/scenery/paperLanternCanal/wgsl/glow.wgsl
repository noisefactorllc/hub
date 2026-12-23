// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    lanterns: f32,
    twilight: f32,
    ripples: f32,
    mist: f32,
    windows: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

fn draw(uv: vec2f) -> vec4f {
    var size: vec2i = vec2i(textureDimensions(worldTex,0));
    var p: vec2f = uv*vec2f(size);
    // At half size the kernel centers land exactly on full-resolution texel boundaries.
    if (size.x % 2 == 0) { p.x = round(p.x); }
    if (size.y % 2 == 0) { p.y = round(p.y); }
    var light: vec3f = vec3f(0.0);
    var weight: f32 = 0.0;
    for (var i: i32 = -2; i<=2; i++) {
        for (var j: i32 = -2; j<=2; j++) {
            var d: vec2f = vec2f(f32(i),f32(j));
            var coord: vec2i = clamp(vec2i(p+3.19*d),vec2i(0),size-vec2i(1));
            var rgb: vec3f = textureLoad(worldTex,coord,0).rgb;
            var w: f32 = exp(-0.221*dot(d,d));
            light += max(rgb-vec3f(0.49),vec3f(0.0))*w;
            weight += w;
        }
    }
    return vec4f(light/weight,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
