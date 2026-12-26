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
@group(0) @binding(1) var worldTex: texture_2d<f32>;

// Isolate incandescent glass and its strongest reflections before exposure.
fn selectLight(p: vec2i) -> vec3f {
    var end: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
    var c: vec3f = textureLoad(worldTex,min(p,end),0).rgb;
    var x: f32 = max(c.r,max(c.g,c.b));
    return c*smoothstep(0.643,1.91,x);
}
fn draw(pixel: vec2f) -> vec4f {
    var pos: vec2i = vec2i(pixel)*4;
    var light: vec3f = vec3f(0.0);
    for (var y: i32 = 0; y<4; y++) {
        for (var x: i32 = 0; x<4; x++) {
            light += selectLight(pos+vec2i(x,y));
        }
    }
    return vec4f(light*0.0625,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
