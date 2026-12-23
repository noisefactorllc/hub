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
@group(0) @binding(1) var fieldTex: texture_2d<f32>;
@group(0) @binding(2) var sunTex: texture_2d<f32>;

fn draw(px: vec2f) -> vec4f {
    // Pack the neighbouring solar depths below the terrain cells.
    // The dust march can then filter visibility with one read per step.
    if (px.y >= 768.0) {
        if (px.x >= 512.0) { return vec4f(0.0); }
        var v: vec2i = min(vec2i(px)-vec2i(0,768),vec2i(510,254));
        return vec4f(textureLoad(sunTex,v,0).x,textureLoad(sunTex,v+vec2i(1,0),0).x,
                    textureLoad(sunTex,v+vec2i(0,1),0).x,textureLoad(sunTex,v+vec2i(1,1),0).x);
    }
    var v: vec2i = min(vec2i(px),vec2i(766));
    return vec4f(textureLoad(fieldTex,v,0).x,textureLoad(fieldTex,v+vec2i(1,0),0).x,
                textureLoad(fieldTex,v+vec2i(0,1),0).x,textureLoad(fieldTex,v+vec2i(1,1),0).x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
