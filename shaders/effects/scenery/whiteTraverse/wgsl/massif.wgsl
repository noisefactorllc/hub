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
    arc: f32,
    drift: f32,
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

// Perspective height chart for the range beyond the cave. Carve
// snowfields between split ridges, with striations running downhill.
fn crest(p: vec2f, center: vec2f, h: f32, slope: f32, lean: f32) -> f32 {
    var q: vec2f = p-center;
    var chain: f32 = abs(q.x+q.y*lean);
    var deep: f32 = abs(q.y-0.37*q.x);
    return h-slope*(0.819*chain+0.541*deep+0.26*length(q));
}
fn draw(pixel: vec2f) -> vec4f {
    var x: f32 = (pixel.x-448.0)/349.125;
    var z: f32 = 21.0+pixel.y*0.4764;
    var p: vec2f = vec2f(x,z*0.0091);
    var grit: f32 = noise2(p*211.3);
    var crags: f32 = fbm(p*vec2f(47.1,19.7));
    var banks: f32 = fbm(p*vec2f(7.93,3.41)+vec2f(11.7));
    var q: vec2f = p+vec2f(0.087*(banks-0.511)+0.033*(crags-0.481),0.057*(crags-0.39));
    var h: f32 = crest(q,vec2f(0.317,0.937),0.251,0.779,0.437);
    h = max(h,crest(q,vec2f(0.071,0.751),0.171,0.741,-0.673));
    h = max(h,crest(q,vec2f(0.761,1.13),0.197,0.673,0.871));
    h = max(h,crest(q,vec2f(-0.411,1.211),0.191,0.619,0.371));
    h = max(h,crest(q,vec2f(0.971,0.707),0.183,0.619,-0.321));
    h = max(h,crest(q,vec2f(0.57,0.491),0.091,0.341,0.471));
    h = max(h,crest(q,vec2f(-0.137,0.541),0.109,0.471,0.741));
    h = max(h,0.17-0.77*abs(p.y-1.391)-0.217*abs(banks-0.473));
    var flute: f32 = abs(fbm(vec2f(q.x+q.y*0.331,q.y)*vec2f(51.1,13.1))-0.471);
    var v: f32 = h+0.067*(banks-0.471)+0.029*(crags-0.447)-0.027*flute+0.0041*(grit-0.5);
    v *= smoothstep(21.0,43.0,z);
    return vec4f(max(-0.19,v)*z,flute,crags,grit);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
