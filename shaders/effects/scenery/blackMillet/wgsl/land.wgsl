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

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn bell(x: f32) -> f32 { return exp(-x*x); }

fn heave(p: vec2f) -> f32 {
    return 0.071*sin(0.64*p.x+0.43*p.y)+0.19*smoothstep(1.67,7.32,p.y)*(0.31+sin(p.x*0.81+0.13*p.y));
}

// A charred bed of cracked clinker and wind-combed ash. Store height
// separately from the amount of heat in the cracks.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(320.0,83.0))/58.0;
    var clast: f32 = fbm(p*5.1);
    var grit: f32 = noise2(p*67.0);
    var q: vec2f = p*5.11+vec2f(1.73*clast);
    var plate: f32 = abs(noise2(q)-0.471);
    var seam: f32 = bell(plate*53.0)*smoothstep(0.61,0.86,noise2(p*7.73));
    var rise: f32 = 0.076*clast+0.023*grit+0.117*plate;
    return vec4f(heave(p)+rise-0.061,clast,grit,seam);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
