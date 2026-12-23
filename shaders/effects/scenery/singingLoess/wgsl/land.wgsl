// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    suspension: f32,
    striation: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn heightAt(p: vec2f, t: f32) -> f32 {
    var u: f32 = p.y*0.25+t;
    var uv: vec2f = vec2f(p.x+1.71*cos(u),4.0*sin(u));
    return 0.091+0.121*noise2(uv*0.71)+0.029*noise2(uv*1.61)+0.007*sin(9.0*p.x+0.91*sin(17.0*u));
}

fn draw(pixel: vec2f) -> vec4f {
    // Share the elevation field between tracing, shading and contact tests.
    var p: vec2f = (pixel-vec2f(320.0,86.0))*0.084;
    var t: f32 = fract(uniforms.time)*6.28318530718;
    var h: f32 = heightAt(p,t);
    return vec4f(h,0.0,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
