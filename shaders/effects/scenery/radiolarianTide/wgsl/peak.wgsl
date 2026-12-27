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
    spines: f32,
    swell: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn draw(pixel: vec2f) -> vec4f {
    var base: vec2i = vec2i(pixel)*8;
    var high: vec2f = vec2f(-4.0);
    for (var y: i32 = 0; y<=8; y++) {
        for (var x: i32 = 0; x<=8; x++) {
            var j: vec2i = min(base+vec2i(x,y),vec2i(639,511));
            var h: vec2f = textureLoad(landTex,j,0).xy;
            high = max(high,h);
        }
    }
    var index: vec2f = floor(pixel);
    var shift: vec2f = vec2f(hashCell(vec2i(index)),hashCell(vec2i(index+vec2f(57.0))));
    var root: vec2f = index*8.0+vec2f(3.27)+1.46*shift;
    var tile: vec2i = vec2i(root);
    var f: vec2f = fract(root);
    var h0: f32 = mix(textureLoad(landTex,tile,0).x,textureLoad(landTex,tile+vec2i(1,0),0).x,f.x);
    var h1: f32 = mix(textureLoad(landTex,tile+vec2i(0,1),0).x,textureLoad(landTex,tile+vec2i(1),0).x,f.x);
    var h: f32 = mix(h0,h1,f.y);
    var p: vec2f = (root-vec2f(319.5,85.5))*0.084;
    var amp: f32 = 0.0;
    if (p.x< -0.83 && p.x> -5.91 && p.y>0.98 && p.y<10.51 && h>0.057 && h<1.47) {
        amp = 0.15+0.259*shift.x;
    }
    return vec4f(high,h,amp);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
