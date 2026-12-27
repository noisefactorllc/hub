// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunrise: f32,
    eruption: f32,
    wind: f32,
    steam: f32,
    frost: f32,
    clarity: f32,
    ripples: f32,
    flurries: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var densityTex: texture_2d<f32>;

fn voxel(p: vec2i, z: i32) -> vec2i {
    return clamp(p,vec2i(0),vec2i(159,63))+vec2i(160*(z%8),64*(z/8));
}
fn transport(p: vec2i, z: i32) -> vec2f {
    var cloud: vec3f = textureLoad(densityTex,voxel(p,z),0).xyz;
    if (cloud.x <= 0.0) { return vec2f(0.0); }
    var shadow: f32 = 0.0;
    for (var i: i32 = 1; i <= 6; i++) {
        if (z+i > 47) { break; }
        var stepSun: vec2i = vec2i(round(vec2f(-1.36,0.45+0.48*uniforms.sunrise)*f32(i)));
        shadow += textureLoad(densityTex,voxel(p+stepSun,z+i),0).x;
    }
    var light: f32 = (0.16+0.84*exp(-0.74*shadow))*(0.63+0.29*cloud.y+0.24*cloud.z);
    return vec2f(cloud.x,cloud.x*light);
}
// Pack the next depth into the same texel as the current slice.
fn draw(px: vec2f) -> vec4f {
    var tile: vec2i = vec2i(px/vec2f(160.0,64.0));
    var z: i32 = tile.x+tile.y*8;
    var p: vec2i = vec2i(px)-tile*vec2i(160,64);
    return vec4f(transport(p,z),transport(p,min(47,z+1)));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
