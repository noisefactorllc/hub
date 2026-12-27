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
@group(0) @binding(1) var cellTex: texture_2d<f32>;
@group(0) @binding(2) var crestTex: texture_2d<f32>;

// Bound each bilinear facet of the reef and the moving air-water boundary.
fn draw(pixel: vec2f) -> vec4f {
    var a: vec2i = vec2i(pixel)*8;
    var bed: f32 = -11.0;
    var ceiling: f32 = 11.0;
    for (var i: i32 = 0; i<64; i++) {
        var u: vec2i = a+vec2i(i%8,i/8);
        var w: vec4f = textureLoad(crestTex,u,0);
        ceiling = min(ceiling,min(min(w.x,w.z),min(w.y,w.w)));
        if (a.x<336 && a.y<504) {
            var r: vec4f = textureLoad(cellTex,u,0);
            bed = max(bed,max(max(r.x,r.z),max(r.y,r.w)));
        }
    }
    return vec4f(bed+0.0001,9.4+2.66666667*ceiling-0.0001,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
