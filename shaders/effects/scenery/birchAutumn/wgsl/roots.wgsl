// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    canopy: f32,
    sunbeams: f32,
    leaves: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var floorTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 32.0;

fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

// The whole cell a value belongs to.
fn cellOf(p: vec2f) -> vec2i { return vec2i(floor(p*vec2f(71.0,83.0)+vec2f(4.0,3.0))); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

fn trail(z: f32) -> f32 {
    var a: f32 = z*TAU/PERIOD_Z;
    return 1.66*sin(a-0.16)-0.691*cos(2.0*a+0.62)+0.236*cos(3.0*a+0.74);
}
fn till(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(clamp(p.x/0.046875+319.5,0.0,638.999),clamp(wrapMod(p.y*32.0-0.5,1024.0),0.0,1023.9999));
    var i: vec2i = vec2i(q);
    var j: vec2i = vec2i(i.x,(i.y+1)%1024);
    var f: vec2f = fract(q);
    return mix(mix(textureLoad(floorTex,i,0),textureLoad(floorTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(floorTex,j,0),textureLoad(floorTex,j+vec2i(1,0),0),f.x),f.y);
}

// Keep a single periodic census for the shadow caster and all tree limbs.
fn draw(pixel: vec2f) -> vec4f {
    var row: f32 = floor(pixel.y);
    var rank: f32 = floor(pixel.x*0.5);
    var side: f32 = 2.0*f32(i32(pixel.x)%2)-1.0;
    var id: vec2f = floor(pixel);
    var a: f32 = hash21(cellOf(id));
    var b: f32 = hash21(cellOf(id+vec2f(3.0,8.73)));
    var c: f32 = hash21(cellOf(id+vec2f(9.0,2.11)));
    var z: f32 = row*2.0+0.148+1.704*a;
    var dx: f32 = 1.62+1.329*b+rank*(1.39+0.861*c);
    if (rank==0.0 && c>0.82) { dx += 1.914; }
    var x: f32 = trail(z)+side*dx;
    var bed: f32 = till(vec2f(x,z)).x;
    var radius: f32 = mix(0.072,0.167,c);
    if (rank>1.0) { radius *= 0.84; }
    return vec4f(x,bed-0.37,z,radius);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
