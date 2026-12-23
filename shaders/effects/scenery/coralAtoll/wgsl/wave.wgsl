// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    caustics: f32,
    coral: f32,
    clarity: f32,
    surface: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn sq(a: f32) -> f32 { return a*a; }

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }

// Directional gravity waves with sharpened crests. Differentiate the
// same heights used for intersection to recover the optical normal.
fn swell(p: vec2f, count: vec2f, amp: f32, offset: f32, steep: f32) -> vec3f {
    var k: vec2f = vec2f(1.047197551,0.698131701)*count;
    var a: f32 = dot(p,k)+offset;
    var s: f32 = sin(a);
    var c: f32 = cos(a);
    return vec3f(s+steep*(s*s-0.5),k*c*(1.0+2.0*steep*s))*amp;
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel - vec2f(1.0)) / 64.0;
    var t: f32 = phase();
    var a: vec3f = swell(p, vec2f(1.0, 2.0), 0.108, -t, 0.165);
    a += swell(p, vec2f(-1.0, 3.0), 0.068, 2.0 * t + 0.37, 0.148);
    a += swell(p, vec2f(3.0, 1.0), 0.036, -2.0 * t + 1.89, 0.172);
    a += swell(p, vec2f(-2.0, 7.0), 0.022, 3.0 * t + 0.21, 0.125);
    a += swell(p, vec2f(6.0, 5.0), 0.0135, -3.0 * t - 0.91, 0.155);
    a += swell(p, vec2f(-7.0, 6.0), 0.0098, -3.0 * t - 1.53, 0.178);
    a += swell(p, vec2f(4.0, 13.0), 0.0092, 4.0 * t + 1.11, 0.105);
    a += swell(p, vec2f(11.0, -9.0), 0.0064, 4.0 * t + 0.89, 0.120);
    a += swell(p, vec2f(-17.0, 11.0), 0.0032, -4.0 * t + 0.94, 0.185);
    a *= 0.48 + 0.82 * uniforms.surface;
    return vec4f(a, sq(a.y) + sq(a.z));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
