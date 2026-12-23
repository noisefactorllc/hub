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
@group(0) @binding(1) var iceTex: texture_2d<f32>;

// Upper bounds for the left wall and cap, lower bounds for the right
// wall and vault. Include the far edge and wrap at the end of the ice.
fn draw(px: vec2f) -> vec4f {
    var lo: vec2i = 4*vec2i(px);
    var hi: vec4f = vec4f(-32.0);
    for (var j: i32 = 0; j <= 4; j++) {
        for (var i: i32 = 0; i <= 4; i++) {
            var v: vec2i = vec2i(min(lo.x+i,383),(lo.y+j)%768);
            var h: vec4f = textureLoad(iceTex,v,0);
            hi = max(hi,h*vec4f(1.0,-1.0,-1.0,1.0));
        }
    }
    return hi*vec4f(1.0,-1.0,-1.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
