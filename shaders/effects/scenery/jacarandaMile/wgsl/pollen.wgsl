// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    flowers: f32,
    breeze: f32,
    sunlight: f32,
    petals: f32,
    wetness: f32,
    lamps: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var driftTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var block: f32 = floor(pixel.x/32.0);
    var intervals: vec2f = vec2f(16.0);
    var tile: vec2f = floor(pixel)-vec2f(32.0*block,0.0);
    var lo: vec2f = tile/intervals-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0)/intervals;
    var low: vec2f = vec2f(1.0)-abs(lo);
    var high: vec2f = vec2f(1.0)-abs(hi);
    var guard: f32 = 0.127+0.011*uniforms.petals;
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane < 4; lane++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j < 20; j++) {
            var id: i32 = i32(block)*80+lane*20+j;
            var p: vec4f = textureLoad(driftTex,vec2i(id,0),0);
            if (p.a < 0.001) { continue; }
            // Fold both directions into the same angular cells. Include
            // each possible copy along the avenue before depth testing.
            var z: f32 = abs(p.z);
            var other: f32 = 40.0-z;
            var a: vec2f = p.xy*low-z*lo;
            var b: vec2f = z*hi-p.xy*high;
            var c: vec2f = p.xy*low-other*lo;
            var e: vec2f = other*hi-p.xy*high;
            var first: f32 = min(min(a.x,b.x),min(a.y,b.y));
            var second: f32 = min(min(c.x,e.x),min(c.y,e.y));
            if (max(first,second)> -guard) { bits = bits | (1u<<u32(j)); }
        }
        words[lane] = f32(bits);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
