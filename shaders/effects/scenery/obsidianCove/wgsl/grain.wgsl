// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    surf: f32,
    foam: f32,
    basalt: f32,
    horizonGlow: f32,
    mist: f32,
    exposure: f32,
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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

// Shared weather and mineral field. The two nearest fracture nuclei
// give a distance to the split. Grain and pits live at finer scales.
fn draw(pixel: vec2f) -> vec4f {
    var q: vec2f = pixel/576.0;
    var p: vec2f = q*23.0;
    var large: f32 = fbm(q*7.0);
    var grain: f32 = noise2(p*10.61);
    var dust: f32 = hashCell(vec2i(floor(pixel)));
    var j: vec2f = p+vec2f(large*1.4,0.17*noise2(p*2.11)+0.051*grain);
    var near1: f32 = 10.0;
    var near2: f32 = 10.0;
    for (var i: i32 = 0; i<9; i++) {
        var u: vec2f = floor(j)+vec2f(f32(i%3),f32(i/3))-vec2f(1.0);
        var r: vec2f = u-j+vec2f(hashCell(vec2i(u)),hashCell(vec2i(u+vec2f(61.0))));
        var d: f32 = dot(r,r);
        near2 = min(near2,max(near1,d));
        near1 = min(near1,d);
    }
    var seam: f32 = sqrt(near2)-sqrt(near1);
    var cut: f32 = smoothstep(0.0,0.061+0.053*uniforms.basalt,seam);
    var rinds: f32 = abs(noise2(j*3.51)-0.5);
    var slag: f32 = 0.41*large+0.076*cut+0.054*grain+0.171*rinds+0.133*grain+0.091*dust+0.121*sqrt(near1);
    return vec4f(large,slag,cut,dust);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
