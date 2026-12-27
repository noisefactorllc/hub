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
@group(0) @binding(1) var seedTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    // Each page stores one set of pods in folded angular coordinates.
    var page: i32 = i32(pixel.x)/96;
    var tile: vec2f = floor(pixel)-vec2f(96.0*f32(page),0.0);
    var lo: vec2f = tile/vec2f(48.0,32.0)-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0)/vec2f(48.0,32.0);
    var l: vec2f = vec2f(1.0)-abs(lo);
    var h: vec2f = vec2f(1.0)-abs(hi);
    var scaleL: vec2f = sqrt(lo*lo+l*l);
    var scaleH: vec2f = sqrt(hi*hi+h*h);
    var words: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i<4; i++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<20; j++) {
            var p: vec4f = textureLoad(seedTex,vec2i(80*page+20*i+j,0),0);
            if (textureLoad(seedTex,vec2i(80*page+20*i+j,1),0).x<0.001) { continue; }
            var bound: f32 = p.w*(1.711+0.051*uniforms.curl);
            p.z = abs(p.z);
            var nearL: vec2f = p.xy*l-p.z*lo+scaleL*bound;
            var nearH: vec2f = p.z*hi-p.xy*h+scaleH*bound;
            if (min(min(nearL.x,nearL.y),min(nearH.x,nearH.y))>=-0.017) { bits = bits | (1u<<u32(j)); }
        }
        words[i] = f32(bits);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
