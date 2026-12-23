// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    sunlight: f32,
    ripples: f32,
    wind: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

// A periodic height field supplies the water intersections, normals
// and projected area of a pencil of rays refracted onto the bed.
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var p: vec2f = pixel/512.0*8.0;
    var h: f32 = 0.0;
    var slope: vec2f = vec2f(0.0);
    var curve: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<9; i++) {
        var k: f32 = f32(i);
        var dir: vec2f = vec2f(2.0,5.0);
        if (i==1) { dir = vec2f(-7.0,3.0); }
        if (i==2) { dir = vec2f(4.0,-11.0); }
        if (i==3) { dir = vec2f(9.0,17.0); }
        if (i==4) { dir = vec2f(-13.0,23.0); }
        if (i==5) { dir = vec2f(-23.0,-21.0); }
        if (i==6) { dir = vec2f(17.0,-41.0); }
        if (i==7) { dir = vec2f(35.0,36.0); }
        if (i==8) { dir = vec2f(-29.0,61.0); }
        var freq: vec2f = dir*0.78539816339;
        var amp: f32 = (0.571+0.71*uniforms.ripples)*0.004371/(1.0+0.213*k*k);
        var phase: f32 = dot(freq,p)+t*(2.0+floor(0.893*k))+k*1.317;
        var height: f32 = sin(phase)*amp;
        h += height;
        slope += freq*(amp*cos(phase));
        curve -= vec3f(freq.x*freq.x,freq.x*freq.y,freq.y*freq.y)*height;
    }
    var delta: vec3f = vec3f(1.0,0.0,1.0)+0.607*curve;
    var area: f32 = abs(delta.x*delta.z-delta.y*delta.y);
    var net: f32 = 0.79*exp(-6.37*area)+0.33*exp(-26.0*area);
    return vec4f(h,slope,net);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
