// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    alpenglow: f32,
    snow: f32,
    clarity: f32,
    ripples: f32,
    mist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

#include "shared/sceneryHash.wgsl"

fn tarnCenterX(z: f32) -> f32 {
    var a: f32 = z*(TAU/PERIOD_Z);
    return 0.62*sin(a)-0.28*cos(2.0*a+0.7);
}

fn bedSurvey(xz: vec2f) -> vec4f {
    var u: f32 = clamp((xz.x+14.4)/0.045-0.5,0.0,638.999);
    var v: f32 = clamp(wrapMod(xz.y/0.0375-0.5,640.0),0.0,639.99994);
    var ix: i32 = i32(u);
    var iy: i32 = i32(v);
    var jy: i32 = (iy+1)%640;
    return mix(mix(textureLoad(bedTex,vec2i(ix,iy),0),textureLoad(bedTex,vec2i(ix+1,iy),0),fract(u)),
               mix(textureLoad(bedTex,vec2i(ix,jy),0),textureLoad(bedTex,vec2i(ix+1,jy),0),fract(u)),fract(v));
}

// Seed the banks in world space. The terrain sample under each trunk is
// shared by the reflected and direct rays, including across the loop seam.
fn draw(pixel: vec2f) -> vec4f {
    var cell: vec2f = floor(pixel)-vec2f(9.0,0.0);
    var a: f32 = nm_scenery_hash(vec2i(round((cell+vec2f(18.14,0.73))*100.0)));
    var b: f32 = nm_scenery_hash(vec2i(round((cell*vec2f(3.71,6.13)+vec2f(0.7,0.31))*100.0)));
    var c: f32 = nm_scenery_hash(vec2i(round((cell.yx+vec2f(12.7,9.21))*100.0)));
    var pos: vec2f = (cell+vec2f(0.25)+vec2f(a,b)*0.50)*1.5;
    var y: f32 = bedSurvey(pos).x;
    var bank: f32 = abs(pos.x-tarnCenterX(pos.y));
    var cluster: f32 = nm_scenery_noise(vec2f(abs(pos.x)*0.52,0.21*pos.y));
    var h: f32 = (1.3+3.25*c)*(0.64+0.66*cluster);
    if (bank<5.84 || y<0.18 || c<0.20+0.18*a || (bank<7.3 && b<0.52)) { return vec4f(0.0); }
    return vec4f(pos.x,y-0.17,pos.y,h);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
