// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    umbra: f32,
    storm: f32,
    corona: f32,
    current: f32,
    flux: f32,
    lift: f32,
    mercury: f32,
    roughness: f32,
    dustfall: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// In each tile RG hold adjacent density slices. BA hold their
// vertical slopes for shading the underside of a rising curl.
fn layer(a: vec2f, b: vec2f, u: vec2f, z: f32) -> vec2f {
    var shift: vec2f = vec2f(193.0*z,73.0*z);
    var x: f32 = mix(hashCell(vec2i(a+shift)),hashCell(vec2i(vec2f(b.x,a.y)+shift)),u.x);
    var y: f32 = mix(hashCell(vec2i(vec2f(a.x,b.y)+shift)),hashCell(vec2i(b+shift)),u.x);
    return vec2f(mix(x,y,u.y),y-x);
}

fn rolling(p: vec3f, rate: f32) -> vec2f {
    var q: vec3f = fract(p)*rate;
    var a: vec3f = floor(q);
    var b: vec3f = a+vec3f(1.0);
    b -= rate*floor(b/rate);
    var f: vec3f = fract(q);
    var v: vec3f = f*f*(vec3f(3.0)-2.0*f);
    var bits: vec2f = mix(layer(a.xy,b.xy,v.xy,a.z),layer(a.xy,b.xy,v.xy,b.z),v.z);
    return vec2f(bits.x,bits.y*f.y*(1.0-f.y)*6.0*rate);
}

fn sampleField(p: vec3f) -> vec2f {
    var base: vec2f = rolling(p,4.0);
    var mid: vec2f = rolling(p+vec3f(0.311,0.741,0.157),8.0);
    var fine: vec2f = rolling(p+vec3f(0.112,0.471,0.719),16.0);
    var ridge: vec2f = rolling(p+vec3f(0.217,0.357,0.633),32.0);
    return base*0.471+mid*0.283+fine*0.157+ridge*0.089;
}

fn draw(pixel: vec2f) -> vec4f {
    var tile: vec2f = floor(pixel/65.0);
    var p: vec3f = vec3f(floor(pixel)-tile*65.0,tile.x+8.0*tile.y)/64.0;
    var a: vec2f = sampleField(p);
    var b: vec2f = sampleField(p+vec3f(0.0,0.0,1.0/64.0));
    return vec4f(a.x,b.x,a.y,b.y);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
