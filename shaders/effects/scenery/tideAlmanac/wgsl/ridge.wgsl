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
    heave: f32,
    wash: f32,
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

fn bell(a: f32) -> f32 { return exp(-a*a); }

// The far cliffs have a separate, coarser column pitch. The escarpment
// bends away in successive steps and thins out towards the headland.
fn draw(pixel: vec2f) -> vec4f {
    var key: vec2f = floor(pixel);
    var layer: f32 = key.y;
    var z: f32 = 0.451*(key.x+0.5);
    var a: f32 = hashCell(vec2i(key));
    var b: f32 = hashCell(vec2i(key+vec2f(31.0,19.0)));
    var ledge: f32 = fbm(vec2f(0.129*z,0.67*layer));
    var height: f32 = 8.611+2.731*ledge-0.107*z;
    height += 1.191*floor(1.371*sin(z*0.371)+0.671*cos(z*0.511))*exp(-0.029*z);
    height += 0.59*hashCell(vec2i(vec2f(floor(key.x/3.0),31.7*layer)));
    var depth: f32 = 0.71+0.611*floor(3.71*noise2(vec2f(0.19*z,layer*0.37)))+0.219*a;
    if (layer==0.0) { height *= 0.379+0.511*ledge; }
    if (layer==1.0) { height += 0.17; }
    if (layer==2.0) { height *= 1.311; }
    height += 0.437*(b-0.5)+0.791*(noise2(vec2f(0.611*z,3.17*layer))-0.51);
    height -= 1.71*bell((z-33.0)*0.261)+2.13*bell((z-51.71)*0.311);
    height *= 1.0-smoothstep(56.0+8.0*layer,83.0+7.0*layer,z);
    if (z<12.9 || height<0.019) { height = -31.0; }
    return vec4f(depth,height,a,ledge);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
