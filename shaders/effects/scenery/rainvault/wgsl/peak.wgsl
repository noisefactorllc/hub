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
    wind: f32,
    runnel: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var base: vec2i = vec2i(pixel)*8;
    var high: vec2f = vec2f(-4.0);
    for (var y: i32 = 0; y<=8; y++) {
        for (var x: i32 = 0; x<=8; x++) {
            var j: vec2i = min(base+vec2i(x,y),vec2i(511,447));
            var h: vec2f = textureLoad(landTex,j,0).xy;
            high = max(high,h);
        }
    }
    // At the corner of each larger tile, store its enclosing height too.
    var top: vec2f = high;
    if (base.x%32==0 && base.y%32==0) {
        for (var j: i32 = 0; j<=32; j++) {
            for (var i: i32 = 0; i<=32; i++) {
                var at: vec2i = min(base+vec2i(i,j),vec2i(511,447));
                top = max(top,textureLoad(landTex,at,0).xy);
            }
        }
    }
    return vec4f(high,top);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
