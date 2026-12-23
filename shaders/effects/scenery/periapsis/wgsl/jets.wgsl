// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    inclination: f32,
    bank: f32,
    eclipse: f32,
    shear: f32,
    ice: f32,
    debris: f32,
    focus: f32,
    corona: f32,
    halo: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

// A phase-conditioned initial flow on a periodic longitude/latitude grid.
// Alternate zonal winds. A row of compact counter-rotating vortices rides
// each shear boundary. The next passes evolve this field from scratch.
fn draw(pixel: vec2f) -> vec4f {
    var ph: f32 = 6.28318530718*fract(uniforms.time);
    var uv: vec2f = pixel/vec2f(512.0,128.0);
    var r: vec2f = uv*6.28318530718;
    var jet: f32 = 5.0*r.y+0.18*sin(6.0*r.x+ph)+0.32*sin(2.0*r.y-ph);
    var speed: vec2f = vec2f(1.65*sin(jet)+0.61*sin(2.0*jet+0.63),0.19*cos(12.0*r.x-ph));
    for (var i: i32 = 0; i<3; i++) {
        var k: f32 = f32(i);
        var count: vec2f = vec2f(10.0+6.0*k,5.0+3.0*k);
        var drift: vec2f = vec2f(0.28*cos(ph+3.5*k),0.094*sin(2.0*ph-1.4*k));
        var p: vec2f = uv*count+drift+vec2f(0.28*sin(r.y*3.0+ph),0.18*cos(r.x*4.0-ph));
        var id: vec2f = floor(p);
        id -= count*floor(id/count);
        var spin: f32 = sin(id.x*37.0+id.y*91.0+20.0*k);
        var delta: vec2f = fract(p)-vec2f(0.5)+vec2f(0.11*sin(id.y*72.0),0.09*spin);
        var tight: f32 = 19.0+5.0*cos(73.0*spin+ph);
        var boundary: f32 = max(abs(delta.x),abs(delta.y));
        var turn: vec2f = vec2f(-delta.y,0.45*delta.x)*(1.0-smoothstep(0.25,0.39,boundary));
        speed += turn*exp(-tight*dot(delta,delta))*(29.0*spin/(1.0+0.45*k));
    }
    return vec4f(speed*(0.45+0.93*uniforms.shear),0.0,0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
