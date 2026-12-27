// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    curve: f32,
    snowline: f32,
    sunburst: f32,
    gold: f32,
    windage: f32,
    needles: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }

fn saw(p: f32, size: f32) -> f32 { return p-floor(p/size)*size; }
fn ridge(p: f32, width: f32) -> f32 { return exp(-sq(p/width)); }

fn periodic(p: vec2f, cells: f32) -> f32 {
    var q: vec2f = vec2f(p.x,p.y*cells/48.0);
    var f: vec2f = fract(q);
    f = f*f*(vec2f(3.0)-2.0*f);
    var a: vec2f = floor(q);
    var y: f32 = saw(a.y,cells);
    var z: f32 = saw(a.y+1.0,cells);
    return mix(mix(hashCell(vec2i(vec2f(a.x,y))),hashCell(vec2i(vec2f(a.x+1.0,y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,z))),hashCell(vec2i(vec2f(a.x+1.0,z))),f.x),f.y);
}

// Bake the track cut in coordinates relative to the rail centreline.
// Heights repeat exactly where the last sleeper meets the first.
fn draw(pixel: vec2f) -> vec4f {
    var x: f32 = (pixel.x-272.0)*0.047;
    var z: f32 = pixel.y/16.0;
    var slope: f32 = periodic(vec2f(0.641*x,z),19.0);
    var lip: f32 = periodic(vec2f(2.117*x,z),65.0);
    var stone: f32 = periodic(vec2f(x*5.71,z),161.0);
    var talus: f32 = abs(2.0*stone-1.0);
    var grit: f32 = periodic(vec2f(x*16.3,z),430.0);
    var bed: f32 = 0.031*(grit-0.5)+0.013*(stone-0.43);
    var right: f32 = smoothstep(1.23,2.21,x+0.318*(lip-0.52));
    // Displace the cut itself along two intersecting families of joints.
    // The exposed edge is broken, with a shallower talus apron below.
    var rake: f32 = 0.98*x+0.25*z+0.34*slope+0.096*lip;
    var rift: f32 = -0.41*x+0.625*z+0.31*slope+0.071*stone;
    var layer: f32 = fract(rake);
    var joint: f32 = min(abs(fract(rift)-0.5),min(1.0-layer,layer));
    var shelf: f32 = smoothstep(0.006,0.14,layer)-layer;
    var rise: f32 = 0.14+(x-1.76)*1.063+1.27*(slope-0.413);
    rise += (0.19*talus+0.62*lip+0.06*grit-0.27);
    rise += (0.67*shelf-0.231*ridge(joint,0.057))*smoothstep(1.58,2.71,x);
    var shoulder: f32 = 0.081+0.247*lip+0.112*talus;
    var bank: f32 = -0.056-1.269*max(0.0,-x-1.38)+shoulder;
    var h: f32 = mix(bed,rise,right);
    h = mix(h,bank,1.0-smoothstep(-2.04,-1.2,x+(lip-0.5)*0.434));
    return vec4f(h,slope,lip,talus);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
