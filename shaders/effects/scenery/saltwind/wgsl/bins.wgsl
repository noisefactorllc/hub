// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunlight: f32,
    flowers: f32,
    wind: f32,
    clouds: f32,
    chop: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var townTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var groupId: i32 = i32(pixel.x)/112;
    var q: vec2f = floor(pixel)-vec2f(112.0*f32(groupId),0.0);
    var lo: vec2f = q/vec2f(56.0,36.0)-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0)/vec2f(56.0,36.0);
    var l: vec2f = vec2f(1.0)-abs(lo);
    var h: vec2f = vec2f(1.0)-abs(hi);
    var words: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i<4; i++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<20; j++) {
            var k: i32 = 80*groupId+20*i+j;
            var p: vec3f = textureLoad(townTex,vec2i(k,0),0).xyz;
            var e: vec3f = textureLoad(townTex,vec2i(k,1),0).xyz;
            // Opposite half-rays share a tile. The intersection still uses signed depth.
            p.z = abs(p.z);
            var nearL: vec2f = (p.xy+e.xy)*l-p.z*lo+abs(lo)*e.z;
            var nearR: vec2f = p.z*hi-(p.xy-e.xy)*h+abs(hi)*e.z;
            if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))>=-0.0003*(1.0+uniforms.altitude)) { bits = bits | (1u<<u32(j)); }
        }
        words[i] = f32(bits);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
