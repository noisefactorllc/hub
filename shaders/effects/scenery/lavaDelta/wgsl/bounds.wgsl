// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    surf: f32,
    sheen: f32,
    twilight: f32,
    incandescence: f32,
    steam: f32,
    ejecta: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var benchTex: texture_2d<f32>;
@group(0) @binding(2) var seaTex: texture_2d<f32>;

// One cell spans whole intervals of both maps. Include the extra
// sample at either edge for interpolation across a cell boundary.
fn draw(pixel: vec2f) -> vec4f {
    var x: i32 = i32(pixel.x)-244;
    var y: i32 = i32(pixel.y);
    var high: f32 = -2.0;
    if (x<48) {
        var lo: i32 = x*6+383;
        var hi: i32 = 767;
        if (x< -64) {
            lo = -390-x*6;
            hi = 304;
        }
        for (var j: i32 = 0; j<8; j++) {
            var z: i32 = (y*6+959+j)%960;
            for (var i: i32 = 0; i<8; i++) {
                var k: i32 = clamp(min(lo,hi-1)+i,0,hi);
                high = max(high,textureLoad(benchTex,vec2i(k,z),0).x);
            }
        }
    }
    var peak: f32 = high;
    high = -2.0;
    if (x>= -12) {
        for (var j: i32 = 0; j<6; j++) {
            var z: i32 = (y*4+639+j)%640;
            for (var i: i32 = 0; i<6; i++) {
                var k: i32 = (x*4+639+i)%640;
                high = max(high,textureLoad(seaTex,vec2i(k,z),0).x);
            }
        }
    }
    return vec4f(peak,high,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
