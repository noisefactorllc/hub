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

fn sq(a: f32) -> f32 { return a*a; }

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }

// Directional gravity waves with sharpened crests. Differentiate the
// same heights used for intersection to recover the optical normal.
fn swell(p: vec2f, count: vec2f, amp: f32, offset: f32, steep: f32) -> vec3f {
    var k: vec2f = vec2f(2.094395102,1.396263402)*count;
    var a: f32 = dot(p,k)+offset;
    var s: f32 = sin(a);
    var c: f32 = cos(a);
    return vec3f(s+steep*(s*s-0.5),k*c*(1.0+2.0*steep*s))*amp;
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(1.0))/128.0;
    var t: f32 = phase();
    var a: vec3f = swell(p,vec2f(1.0,2.0),0.103,-t,0.137);
    a += swell(p,vec2f(-1.0,3.0),0.063,2.0*t+0.37,0.117);
    a += swell(p,vec2f(3.0,1.0),0.031,-2.0*t+1.89,0.146);
    a += swell(p,vec2f(-2.0,7.0),0.017,3.0*t+0.21,0.088);
    a += swell(p,vec2f(6.0,5.0),0.0097,-3.0*t-0.91,0.123);
    a += swell(p,vec2f(-7.0,6.0),0.0068,-3.0*t-1.53,0.163);
    a += swell(p,vec2f(4.0,13.0),0.0073,4.0*t+1.11,0.067);
    a += swell(p,vec2f(11.0,-9.0),0.0048,4.0*t+0.89,0.082);
    a += swell(p,vec2f(-17.0,11.0),0.002,-4.0*t+0.94,0.17);
    a += swell(p,vec2f(13.0,29.0),0.00149,6.0*t-0.71,0.029);
    a += swell(p,vec2f(29.0,38.0),0.000771,-7.0*t+1.319,0.051);
    a *= 0.027+0.071*uniforms.ripples;
    return vec4f(a,sq(a.y)+sq(a.z));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
