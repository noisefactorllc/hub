// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    orbit: f32,
    track: f32,
    altitude: f32,
    starlight: f32,
    lamps: f32,
    brass: f32,
    polish: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;

fn softThresh(c: vec3f, th: f32) -> vec3f {
    var l: f32 = max(c.r, max(c.g, c.b));
    return max(c - vec3f(th * 0.72), vec3f(0.0)) * smoothstep(th, th + 0.55, l);
}

fn draw(uv: vec2f) -> vec4f {
    var size: vec2i = vec2i(textureDimensions(worldTex,0));
    var p: vec2i = vec2i(uv*vec2f(size)-vec2f(0.49));
    var sum: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<4; i++) {
        var cell: vec2i = clamp(p+vec2i(i%2,i/2),vec2i(0),size-vec2i(1));
        sum += softThresh(textureLoad(worldTex,cell,0).rgb,0.514);
    }
    return vec4f(sum*0.25,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
