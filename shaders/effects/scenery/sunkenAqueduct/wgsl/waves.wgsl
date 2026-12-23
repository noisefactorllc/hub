// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunlight: f32,
    ripples: f32,
    mist: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn phase() -> f32 { return 6.28318531*fract(uniforms.time); }

// Travel is an integral number of wave periods along the canal.
// Store elevation and its analytic derivatives together.
fn wave(p: vec2f, k: vec2f, offset: f32, amp: f32) -> vec3f {
    var a: f32 = dot(p,k)+offset;
    return amp*vec3f(sin(a),k*cos(a));
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (floor(pixel)-vec2f(128.0,0.0))*vec2f(0.0625,0.031640625);
    var t: f32 = phase();
    var h: vec3f = wave(p,vec2f(1.731,3.102807559),t,0.0101);
    h += wave(p,vec2f(-2.73,5.429913228),-2.0*t,0.0064);
    h += wave(p,vec2f(3.173,8.920571732),3.0*t,0.0041);
    h += wave(p,vec2f(-5.817,12.023379292),-4.0*t,0.0029);
    h += wave(p,vec2f(7.313,18.616845355),5.0*t,0.0021);
    h += wave(p,vec2f(-12.62,25.210311418),6.0*t,0.0012);
    h += wave(p,vec2f(9.24,32.579479371),-7.0*t,0.00081);
    h += wave(p,vec2f(-6.36,42.275752993),8.0*t,0.00064);
    h += wave(p,vec2f(21.31,38.009392599),-5.0*t,0.00058);
    return vec4f(h*(0.089+0.574*uniforms.ripples),1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
