// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunlight: f32,
    sunAngle: f32,
    cypress: f32,
    patina: f32,
    warmth: f32,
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

fn strata(origin: vec2f) -> f32 {
    var p: vec2f = origin;
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    for (var i: i32 = 0; i < 5; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}


// A seamless tile of weathered plaster, quarry stone and fine mineral grain.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = pixel/512.0;
    var w: vec2f = p*p*(vec2f(3.0)-2.0*p);
    var a: vec2f = p*8.0;
    var b: vec2f = vec2f(8.0,0.0);
    var f: f32 = mix(mix(strata(a),strata(a-b),w.x),mix(strata(a-b.yx),strata(a-b-b.yx),w.x),w.y);
    var n: f32 = mix(mix(noise2(a),noise2(a-b),w.x),mix(noise2(a-b.yx),noise2(a-b-b.yx),w.x),w.y);
    var h: f32 = hashCell(vec2i(pixel));
    f = 0.5+(f-0.5)*(0.67+0.64*uniforms.patina);
    return vec4f(f,n,h,mix(mix(noise2(8.0*a),noise2(8.0*(a-b)),w.x),mix(noise2(8.0*(a-b.yx)),noise2(8.0*(a-b-b.yx)),w.x),w.y));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
