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
@group(0) @binding(1) var sandTex: texture_2d<f32>;

// Include the shared corner samples on the far edges of each tile.
fn draw(pixel: vec2f) -> vec4f {
    var base: vec2i = vec2i(floor(pixel)*8.0);
    var top: f32 = -3.0;
    var tuft: f32 = 0.0;
    var root: vec2f = vec2f(0.0);
    for (var y: i32 = 0; y<=8; y++) {
        for (var x: i32 = 0; x<=8; x++) {
            var cell: vec2i = (base+vec2i(x,y))%vec2i(768);
            var data: vec4f = textureLoad(sandTex,cell,0);
            top = max(top,data.x);
            if (x>1 && x<6 && y>1 && y<7 && data.z>tuft) {
                tuft = data.z;
                root = vec2f(f32(x),f32(y));
            }
        }
    }
    return vec4f(top+0.00001,tuft,root);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
