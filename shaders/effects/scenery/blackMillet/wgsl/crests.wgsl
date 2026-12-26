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
    wind: f32,
    ember: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var hillTex: texture_2d<f32>;

// The envelope holds actual terrain and flame height. Use it to skip
// groups of samples in valleys hidden below the ray.
fn draw(pixel: vec2f) -> vec4f {
    var x: i32 = i32(pixel.x);
    var y: i32 = i32(pixel.y)*4;
    var bounds: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i<4; i++) {
        var h: vec4f = textureLoad(hillTex,vec2i(x,y+i),0);
        bounds[i] = h.x+0.883*h.y+0.067;
    }
    return bounds;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
