// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    surge: f32,
    altitude: f32,
    sunrays: f32,
    kelpGlow: f32,
    clarity: f32,
    school: f32,
    plankton: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var branchTex: texture_2d<f32>;

// A tile has a small set of occupied stipe intervals. All bits in each
// lane survive the round trip through a single floating-point channel.
fn draw(pixel: vec2f) -> vec4f {
    var group: i32 = i32(pixel.x)/96;
    var tile: vec2f = vec2f(f32(i32(pixel.x)%96),floor(pixel.y));
    var rear: bool = i32(pixel.x)%96>=48;
    var row: i32 = i32(pixel.y)/72;
    var middle: vec2f = vec2f(f32(i32(pixel.x)%96)+0.5,pixel.y-72.0)*vec2f(0.1875,0.3333333333)-vec2f(9.0,0.0);
    var result: vec4f = vec4f(0.0);
    for (var k: i32 = 0; k<4; k++) {
        var word: u32 = 0u;
        for (var i: i32 = 0; i<24; i++) {
            var b: vec4f = textureLoad(branchTex,vec2i(group*96+k*24+i,row),0);
            var c: vec2f = vec2f(0.0);
            if (row==1) {
                var err: vec2f = abs(middle-b.xy);
                err.y = min(err.y,24.0-err.y);
                c = b.zw+vec2f(0.09375,0.16666667)-err;
            } else {
                // The camera row carries a pair of integer tile bounds
                // in each channel. The sunlight row is left uncompressed.
                var behind: vec4f = floor(b*(1.0/128.0));
                var box: vec4f = b-128.0*behind;
                if (rear) { box = behind; }
                c = min(tile-box.xy,box.zw-tile);
            }
            if (min(c.x,c.y)>=0.0) { word = word | (1u<<u32(i)); }
        }
        result[k] = f32(word);
    }
    return result;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
