// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    fill: f32,
    pressure: f32,
    lamps: f32,
    weather: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var stoneSampler: sampler;
@group(0) @binding(2) var stoneTex: texture_2d<f32>;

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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn tide() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn level() -> f32 { return -0.291+0.761*uniforms.fill+0.037*sin(2.0*tide()); }

fn stoneAt(texel: vec2f) -> vec4f {
    var p: vec2f = clamp(texel,vec2f(0.0),vec2f(766.999));
    var i: vec2i = vec2i(p);
    var f: vec2f = fract(p);
    var low: vec4f = mix(textureLoad(stoneTex,i,0),textureLoad(stoneTex,i+vec2i(1,0),0),f.x);
    var high: vec4f = mix(textureLoad(stoneTex,i+vec2i(0,1),0),textureLoad(stoneTex,i+vec2i(1,1),0),f.x);
    return mix(low,high,f.y);
}
fn mineral(q: vec2f) -> vec4f {
    return stoneAt(abs(fract(q*0.179)*2.0-vec2f(1.0))*767.0);
}

// Fractured courses share a relief field between direct and reflected
// rays. Water gathers along the same stone joints that support moss.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (floor(pixel)-vec2f(28.0,81.0))/70.0;
    var m: vec4f = mineral(0.67*p);
    var s: vec4f = mineral(p*2.4+vec2f(7.113));
    var tile: vec2f = p*vec2f(0.809,1.646);
    tile.y += 0.053*(m.x-0.5)+0.047*(s.y-0.5);
    var row: f32 = floor(tile.y);
    tile.x *= 0.82+0.42*hashCell(vec2i(vec2f(row,172.0)));
    tile.x += 0.473*row+0.151*sin(row*3.7)+0.13*sin(3.0*tile.x+1.793*row);
    var blockId: vec2f = floor(tile);
    var seed: f32 = hashCell(vec2i(blockId));
    var large: f32 = hashCell(vec2i(blockId+vec2f(23.71,33.71)));
    var gap: vec2f = (vec2f(0.5)-abs(fract(tile)-vec2f(0.5)))*vec2f(1.193,0.581);
    var wear: f32 = 0.054*(m.y-0.436)+0.017*(s.x-0.47)+0.012*s.z;
    var edge: f32 = min(gap.x,gap.y)-wear;
    var bevel: f32 = smoothstep(-0.008,0.053,edge);
    var mortar: f32 = smoothstep(-0.009,0.017,edge);
    var rain: f32 = mineral(p*vec2f(0.741,0.157)+vec2f(0.031*m.y)).z;
    var trickle: f32 = m.x*0.76+0.265*rain+0.166*s.x+0.083*large;
    var green: f32 = smoothstep(0.591,0.825,trickle+uniforms.weather*0.067+0.216*(1.0-bevel)+0.041*sin(row));
    var pits: f32 = 0.011*(m.x-0.5)+0.011*(m.y-0.5)+0.008*(s.x-0.5);
    var depth: f32 = 0.011+0.019*(1.0-seed)+0.024*(1.0-bevel)+pits-0.021*green;
    return vec4f(clamp(depth,0.001,0.061),mortar,green,seed);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
