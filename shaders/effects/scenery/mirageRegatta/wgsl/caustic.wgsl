// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    spray: f32,
    daylight: f32,
    caustics: f32,
    breakers: f32,
    cloudsHigh: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var seaTex: texture_2d<f32>;

// Follow refracted ray bundles onto two receiver depths. Measure
// compression of the footprint in both axes, regularizing folded rays.
fn bend(cell: vec2i) -> vec2f {
    var size: vec2i = vec2i(768,512);
    var slope: vec2f = textureLoad(seaTex,(cell+size)%size,0).yz;
    return slope*(0.271+0.031*uniforms.wind);
}
fn convergence(at: vec2i, depth: f32) -> f32 {
    var p: vec2i = at;
    for (var i: i32 = 0; i<3; i++) {
        var shift: vec2f = bend(p)*depth*64.0;
        p = at-vec2i(floor(shift+vec2f(0.5)));
    }
    var d: vec2i = vec2i(2,0);
    var u: vec2f = vec2f(1.0,0.0)+(bend(p+d)-bend(p-d))*depth*16.0;
    var v: vec2f = vec2f(0.0,1.0)+(bend(p+d.yx)-bend(p-d.yx))*depth*16.0;
    var jac: f32 = abs(u.x*v.y-u.y*v.x);
    var miss: vec2f = vec2f(p-at)+bend(p)*depth*64.0;
    return (0.117+0.883*exp(-0.21*dot(miss,miss)))/(0.183+jac);
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2i = vec2i(pixel);
    var a: f32 = convergence(p,0.619);
    var b: f32 = convergence(p,1.071);
    return vec4f(a,b,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
