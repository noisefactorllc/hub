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
@group(0) @binding(1) var plateTex: texture_2d<f32>;
@group(0) @binding(2) var bankTex: texture_2d<f32>;

// Pack each bilinear cell into one texel, including its far corner.
// The roof and the submerged rock share this lookup in both eyes.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2i = vec2i(pixel);
    if (p.y<768) {
        var q: vec2i = min(p+vec2i(1),vec2i(767));
        return vec4f(textureLoad(plateTex,p,0).x,
                    textureLoad(plateTex,vec2i(q.x,p.y),0).x,
                    textureLoad(plateTex,vec2i(p.x,q.y),0).x,
                    textureLoad(plateTex,q,0).x);
    }
    var a: vec2i = min(vec2i(p.x,p.y-768),vec2i(639,575));
    var b: vec2i = min(a+vec2i(1),vec2i(639,575));
    return vec4f(textureLoad(bankTex,a,0).x,
                textureLoad(bankTex,vec2i(b.x,a.y),0).x,
                textureLoad(bankTex,vec2i(a.x,b.y),0).x,
                textureLoad(bankTex,b,0).x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
