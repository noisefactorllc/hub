// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    drift: f32,
    altitude: f32,
    sunbeam: f32,
    clarity: f32,
    caustics: f32,
    ripples: f32,
    foliage: f32,
    mist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

fn softThresh(c: vec3f, th: f32) -> vec3f {
    var l: f32 = max(c.r, max(c.g, c.b));
    return max(c - vec3f(th * 0.72), vec3f(0.0)) * smoothstep(th, th + 0.55, l);
}

fn worldAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(worldTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(worldTex,i,0),textureLoad(worldTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(worldTex,i+vec2i(0,1),0),textureLoad(worldTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn draw(uv: vec2f) -> vec4f {
    var px: vec2f = 1.0 / max(uniforms.resolution, vec2f(1.0));
    var th: f32 = mix(0.92, 0.74, clamp(uniforms.sunbeam, 0.0, 1.0));
    var acc: vec3f = vec3f(0.0);
    var wSum: f32 = 0.0;
    for (var j: i32 = -2; j <= 2; j++) {
        for (var i: i32 = -2; i <= 2; i++) {
            var off: vec2f = vec2f(f32(i), f32(j)) * px * 3.2;
            var w: f32 = exp(-0.22 * f32(i * i + j * j));
            var s: vec3f = worldAt(uv+off).rgb;
            acc += softThresh(s, th) * w;
            wSum += w;
        }
    }
    var glow: vec3f = acc / max(wSum, 0.0001);
    var tint: vec3f = mix(vec3f(0.86, 1.04, 1.02), vec3f(0.96, 1.08, 0.96), clamp(uniforms.caustics, 0.0, 1.0) * 0.45);
    return vec4f(glow * tint, 1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
