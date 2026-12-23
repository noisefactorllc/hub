// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    subsurface: f32,
    glaze: f32,
    spindrift: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var edgeTex: texture_2d<f32>;

fn draw(px: vec2f) -> vec4f {
    var cap: vec4f = vec4f(-32.0);
    for (var j: i32 = -3; j <= 3; j++) {
        for (var i: i32 = -3; i <= 3; i++) {
            var v: vec2i = vec2i(clamp(i32(px.x)+i,0,95),(i32(px.y)+192+j)%192);
            var h: vec4f = textureLoad(edgeTex,v,0);
            cap = max(cap,h*vec4f(1.0,-1.0,-1.0,1.0));
        }
    }
    return cap*vec4f(1.0,-1.0,-1.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
