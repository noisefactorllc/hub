// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunset: f32,
    storm: f32,
    curl: f32,
    ferrous: f32,
    sway: f32,
    charge: f32,
    buoyancy: f32,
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

fn sq(a: f32) -> f32 { return a*a; }

fn bell(d: f32) -> f32 { return exp(-d*d); }

fn summit(dir: vec2f, layer: f32) -> f32 {
    var p: vec2f = dir*(6.711+layer*3.71)+vec2f(13.117*layer);
    var h: f32 = fbm(p);
    var rough: f32 = fbm(p*5.71+vec2f(3.71))*0.49;
    var ridge: f32 = 1.0-abs(2.0*h-1.0);
    var alpine: f32 = fbm(p*9.13+vec2f(0.1,layer));
    var ground: f32 = (0.019+0.019*sq(ridge)+0.029*rough);
    ground += (0.49-abs(alpine-0.49))*0.051;
    var crest: f32 = 0.059*exp(-26.71*abs(dir.x-0.077+layer*0.49))*(0.63+0.97*alpine);
    crest += 0.053*exp(-19.0*abs(dir.x-0.591+layer*0.11))*(0.53+1.11*alpine);
    crest -= 0.061*bell((dir.x-0.261)*12.3);
    return ground+crest-0.029*layer;
}
// The silhouettes are functions of azimuth alone. Evaluate the strata
// once per meridian and retain the full horizontal sampling density.
fn draw(pixel: vec2f) -> vec4f {
    var w: f32 = (pixel.x/1728.0-0.5)*2.0;
    var theta: f32 = w*(1.183+1.95859265*abs(w));
    var v: vec2f = vec2f(sin(theta),cos(theta));
    return vec4f(summit(v,0.0),summit(v,1.0),summit(v,2.0),1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
