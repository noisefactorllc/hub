// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    cascades: f32,
    emerald: f32,
    sunbeams: f32,
    moss: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var stemTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var page: i32 = i32(pixel.x)/56;
    var tile: vec2f = floor(pixel)-vec2f(56.0*f32(page),0.0);
    var intervals: vec2f = vec2f(28.0,21.0);
    var lo: vec2f = tile/intervals-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0)/intervals;
    var low: vec2f = vec2f(1.0)-abs(lo);
    var high: vec2f = vec2f(1.0)-abs(hi);
    var h: vec2f = sqrt(high*high+hi*hi);
    var l: vec2f = sqrt(low*low+lo*lo);
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane<4; lane++) {
        var mask: u32 = 0u;
        for (var j: i32 = 0; j<24; j++) {
            var k: i32 = page*96+lane*24+j;
            var a: vec4f = textureLoad(stemTex,vec2i(k,0),0);
            var b: vec4f = textureLoad(stemTex,vec2i(k,1),0);
            if (max(a.z,b.z)+a.w<0.0 || min(a.z,b.z)-a.w>22.0) { continue; }
            var nearL: vec2f = max(a.xy*low-a.z*lo,b.xy*low-b.z*lo)+l*a.w;
            var nearR: vec2f = max(a.z*hi-a.xy*high,b.z*hi-b.xy*high)+h*a.w;
            if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))>=-0.004) {
                mask = mask | (1u<<u32(j));
            }
        }
        words[lane] = f32(mask);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
