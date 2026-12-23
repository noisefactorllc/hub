// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    eruption: f32,
    wind: f32,
    charge: f32,
    river: f32,
    shimmer: f32,
    embers: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn rnd(j: f32) -> f32 {
    return hashCell(vec2i(vec2f(j,87.0)));
}

fn sq(x: f32) -> f32 {
    return x*x;
}

fn scaleView() -> f32 {
    return max(1.0/uniforms.resolution.y,1.12/uniforms.resolution.x);
}

fn view(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)*scaleView();
}

fn summit(pixel: vec2f) -> vec2f {
    return view(pixel)/(0.85+0.34*uniforms.approach)+vec2f(0.279*(uniforms.travel-0.5),0.091*(uniforms.altitude-0.5)+0.076);
}
// Evaluate trajectories once per fragment of rock for a seekable exposure.
fn draw(pixel: vec2f) -> vec4f {
    var id: f32 = floor(pixel.x);
    var seed: f32 = rnd(121.0+id);
    var r: f32 = rnd(id+21.0);
    var side: f32 = (step(36.0,id)*2.0-1.0)*rnd(id+156.0);
    // Sample pressure at launch. Ejecta already in flight retain their
    // speed as the next surge builds in the vent.
    var rate: f32 = 3.0+floor(4.0*r);
    var age: f32 = fract(rate*fract(uniforms.time)+rnd(id+245.0));
    var launch: f32 = 6.2831853*(fract(uniforms.time)-age/rate);
    var surge: f32 = sq(sq(0.5+0.5*cos(3.0*launch-0.11)));
    var lift: f32 = 0.278+(0.613+0.453*surge)*seed*seed+0.13*surge;
    var vx: f32 = side*(0.107+0.174*r);
    var x: f32 = side*0.036+vx*age;
    var point: vec2f = vec2f(x,age*(lift-(lift+0.32)*age));
    var v: vec2f = vec2f(vx,lift-2.0*age*(lift+0.32));
    if (pixel.y<1.0) { return vec4f(point,-(0.014+0.015*r)*v); }
    var size: f32 = 0.000611+0.00171*r*r;
    var k: f32 = smoothstep(0.0,0.028,age)*(1.0-smoothstep(0.72,0.979,age))*(0.52+0.69*surge);
    return vec4f(vec3f(3.63,0.143+(0.76+0.61*seed)*sq(1.0-age),0.034+0.14*surge)*k,size);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
