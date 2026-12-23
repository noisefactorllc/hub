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
@group(0) @binding(1) var dayTex: texture_2d<f32>;

// Four corners of the beam irradiance per texel. Evaluate canopy
// transmittance once here for the direct and reflected sightlines.
fn beamAt(ij: vec2i) -> f32 {
    var q: vec2f = (vec2f(ij)+vec2f(0.5)-vec2f(256.0))/46.0+vec2f(0.391,3.271);
    var v: vec2f = (q-vec2f(0.41,3.11))*vec2f(0.47,0.417);
    var across: f32 = q.x - 0.13*q.y;
    var shafts: f32 = 0.21+0.89*exp(-28.7*(across-0.071)*(across-0.071));
    shafts += 0.81*exp(-59.1*(across+0.484)*(across+0.484));
    shafts += 0.69*exp(-37.1*(across-0.791)*(across-0.791));
    return textureLoad(dayTex,ij,0).w*exp(-dot(v,v))*shafts;
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2i = vec2i(pixel);
    return vec4f(beamAt(p),beamAt(p+vec2i(1,0)),beamAt(p+vec2i(0,1)),beamAt(p+vec2i(1)));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
