// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    umbra: f32,
    storm: f32,
    corona: f32,
    current: f32,
    flux: f32,
    lift: f32,
    mercury: f32,
    roughness: f32,
    dustfall: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var crestTex: texture_2d<f32>;

// Each angular interval stores upper bounds for successive radial spans.
// Combine both section endpoints so the bound also covers interpolation.
fn draw(pixel: vec2f) -> vec4f {
    var x: i32 = min(1535,i32(pixel.x));
    var result: vec4f = vec4f(0.0);
    var height: f32 = -128.0;
    for (var j: i32 = 0; j<4; j++) {
        for (var i: i32 = 0; i<8; i++) {
            var p: vec2i = vec2i(x,j*8+i);
            height = max(height,max(textureLoad(crestTex,p,0).w,textureLoad(crestTex,vec2i((x+1)%1536,p.y),0).w));
        }
        result[j] = height;
    }
    return result;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
