// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    lamps: f32,
    wetness: f32,
    twilight: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var lightTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var idx: vec2i = vec2i(pixel);
    var hi: vec2i = vec2i(textureDimensions(lightTex,0))-vec2i(1);
    var sum: f32 = 0.0;
    var light: vec3f = vec3f(0.0);
    for (var k: i32 = -8; k<=8; k++) {
        var x: f32 = f32(k);
        var fall: f32 = exp(-0.0481*x*x)+0.71*exp(-0.79*x*x);
        sum += fall;
        light += textureLoad(lightTex,clamp(idx+vec2i(0,k),vec2i(0),hi),0).rgb*fall;
    }
    return vec4f(light/sum,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
