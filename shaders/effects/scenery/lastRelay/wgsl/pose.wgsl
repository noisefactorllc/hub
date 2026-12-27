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
    scan: f32,
    ion: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var landTex: texture_2d<f32>;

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

fn fbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

fn loopTime() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn landAt(p: vec2f) -> vec4f {
    let uv = vec2f(p.x/(2.619*(p.y+4.0))+0.5,log(max(0.0001,1.0+p.y/4.0))/2.917);
    let q = clamp(uv*vec2f(1024.0,704.0)-vec2f(0.5),vec2f(0.0),vec2f(1022.999,702.999));
    let i = vec2i(q);
    let f = fract(q);
    return mix(mix(textureLoad(landTex,i,0),textureLoad(landTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0),textureLoad(landTex,i+vec2i(1,1),0),f.x),f.y);
}
// All stations are surveyed against the same wet ground as their footings.
fn draw(pixel: vec2f) -> vec4f {
    var d: i32 = i32(pixel.y);
    var t: f32 = loopTime();
    var base: vec2f = vec2f(-6.141,13.91);
    var radius: f32 = 4.697;
    var yaw: f32 = 0.941;
    var elevation: f32 = 0.512;
    if (d==1) { base = vec2f(-25.33,32.71); radius = 3.721; yaw = 1.279; elevation = 0.583; }
    if (d==2) { base = vec2f(1.337,31.961); radius = 2.987; yaw = 0.784; elevation = 0.561; }
    if (d==3) { base = vec2f(6.985,25.89); radius = 3.57; yaw = 0.733; elevation = 0.691; }
    if (d==4) { base = vec2f(21.14,39.71); radius = 3.029; yaw = 0.427; elevation = 0.573; }
    if (d==5) { base = vec2f(37.49,48.11); radius = 2.831; yaw = 0.337; elevation = 0.639; }
    var phase: f32 = f32(d)*1.217;
    var elev: f32 = elevation+0.231*(uniforms.scan-0.53)+0.073*sin(t+phase)+0.023*cos(2.0*t-phase);
    var a: f32 = yaw+0.193*(uniforms.scan-0.53)+0.059*cos(t+phase);
    var axis: vec3f = vec3f(sin(a)*cos(elev),sin(elev),-cos(a)*cos(elev));
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),axis));
    var y: f32 = landAt(base).r;
    var origin: vec3f = vec3f(base.x,y,base.y);
    var hub: vec3f = origin+vec3f(0.0,1.093*radius,0.0)+axis*radius*0.131;
    if (pixel.x<1.0) { return vec4f(hub,radius); }
    if (pixel.x<2.0) { return vec4f(axis,0.753*radius); }
    if (pixel.x<3.0) { return vec4f(right,y); }
    return vec4f(origin,0.316*radius);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
