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
@group(0) @binding(1) var selectTex: texture_2d<f32>;
@group(0) @binding(2) var maskTex: texture_2d<f32>;
@group(0) @binding(3) var branchTex: texture_2d<f32>;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }
fn firstBit(mask: u32) -> i32 {
    return i32(bitcast<u32>(f32(mask&(~mask+1u)))>>23u)-127;
}
// Accumulate optical depth at successive heights. Filter the projected
// width in world units to represent the finite incoming cone of light.
fn shadeHalf(q: vec2f, axis: vec2f, a: f32, b: f32, width: f32) -> vec4f {
    var u: f32 = sat(dot(axis,q)/max(0.000001,dot(axis,axis)));
    var v: vec2f = (q-axis*u)/width;
    var density: f32 = sq(sat(1.0-dot(v,v)));
    var h: f32 = mix(a,b,u);
    return density*clamp(vec4f(0.411*h+0.17)-vec4f(0.0,1.0,2.0,3.0),vec4f(0.0),vec4f(1.0));
}
fn draw(pixel: vec2f) -> vec4f {
    var center: vec2f = vec2f(pixel.x,pixel.y-1.0)/16.0;
    center.y = wrapMod(center.y,24.0);
    var tile: vec2i = vec2i(min(vec2f(95.0,71.0),floor(center*vec2f(5.333333333,3.0))))+vec2i(0,72);
    var p: vec2f = center-vec2f(9.0,0.0);
    var groups: vec4f = textureLoad(selectTex,tile,0);
    var optical: vec4f = vec4f(0.0);
    for (var k: i32 = 0; k<4; k++) {
        var pages: u32 = u32(groups[k]);
        for (var i: i32 = 0; i<24; i++) {
            if (pages==0u) { break; }
            var page: i32 = firstBit(pages);
            pages = pages&(pages-1u);
            var word: u32 = u32(textureLoad(maskTex,tile+vec2i(96*page,0),0)[k]);
            for (var j: i32 = 0; j<24; j++) {
                if (word==0u) { break; }
                var id: i32 = page*96+k*24+firstBit(word);
                word = word&(word-1u);
                var a: vec4f = textureLoad(branchTex,vec2i(id,2),0);
                var b: vec4f = textureLoad(branchTex,vec2i(id,3),0);
                var h: vec4f = textureLoad(branchTex,vec2i(id,4),0);
                var d: vec2f = p-a.xy;
                d.y = wrapMod(d.y+12.0,24.0)-12.0;
                var front: vec4f = shadeHalf(d,a.zw,h.x,h.y,b.z);
                var back: vec4f = shadeHalf(d-a.zw,b.xy-a.zw,h.y,h.z,b.z*0.81);
                optical += b.w*max(front,back);
            }
        }
    }
    return optical;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
