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
    draft: f32,
    flame: f32,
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

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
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

fn contour(p: vec2f) -> vec4f {
    let uv = vec2f(p.x/(2.88*(3.0+p.y))+0.5,log(max(0.0001,1.0+0.25*p.y))/3.2);
    let q = clamp(uv*vec2f(1024.0,640.0)-vec2f(0.5),vec2f(0.0),vec2f(1022.99,638.99));
    let i = vec2i(q);
    let f = fract(q);
    return mix(mix(textureLoad(landTex,i,0),textureLoad(landTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0),textureLoad(landTex,i+vec2i(1,1),0),f.x),f.y);
}

// Keep swarms in depth bands. Each launch site has an independent
// crosswind and each light rolls slightly on its own bamboo hoop.
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var i: f32 = floor(pixel.y);
    var g: f32 = floor(i/8.0);
    var u: f32 = hashCell(vec2i(vec2f(i,73.0)));
    var b: f32 = hashCell(vec2i(vec2f(i,51.0)));
    var c: f32 = hashCell(vec2i(vec2f(i,117.0)));
    var key: f32 = hashCell(vec2i(vec2f(i,29.0)));
    var phase: f32 = 6.28318530718*key;
    var a: f32 = t+phase;
    var r: f32 = 0.071+0.143*hashCell(vec2i(vec2f(i,35.0)));
    var z: f32 = 19.0+g*4.82+u*9.78;
    var x: f32 = 1.42*(hashCell(vec2i(vec2f(g,85.0)))-0.445);
    x += (b-0.5)*0.247+0.031*sin(a);
    var y: f32 = (0.191-0.0079*g)*(c+0.23)+0.033*sin(a+3.741*u)-0.031;
    y += (0.037+0.073*(1.0-g/25.0))*(uniforms.draft-0.5);
    var center: vec3f = vec3f(x*z,1.31+z*y,z);
    var axis: vec3f = normalize(vec3f(0.201*sin(a)+0.067*cos(2.0*t),1.0,0.16*cos(a)));
    var yaw: f32 = phase+0.87*sin(a);
    if (g<1.0) {
        r = 0.064+0.054*c;
        center = vec3f(-9.83+21.9*u+0.573*sin(a),1.833+2.87*c+0.66*cos(a)+uniforms.draft,16.19+4.41*b);
        if (i==0.0) {
            r = 0.921;
            center = vec3f(-1.769+0.311*sin(t+0.214),3.146+0.28*(uniforms.draft-0.41)+0.21*sin(t+0.32),5.157+0.331*cos(t));
            axis = normalize(vec3f(0.164+0.171*sin(t+0.2),1.0,0.062+0.023*cos(2.0*t)));
            yaw = 0.171+0.863*sin(t+0.05);
        }
        if (i==1.0) {
            r = 0.472;
            center = vec3f(0.887+0.61*sin(t+0.25),2.633+0.33*(uniforms.draft-0.51)+0.381*sin(t+0.57),9.391+0.613*sin(t));
            axis = normalize(axis+vec3f(0.0,0.0,0.136));
        }
        if (i==2.0) {
            r = 0.359;
            center = vec3f(4.897+0.793*sin(t+0.357),4.62+0.37*cos(2.0*t+1.423),15.873+0.817*cos(t));
        }
    }
    if (g>=19.0) {
        // Follow the contours of the planted banks. The launch lamps
        // share the paper, shadow and reflection paths of the flyers.
        var tier: f32 = g-19.0;
        var place: f32 = i-8.0*g;
        var lateral: f32 = (place-5.29)*(1.121+0.583*tier)+0.54*(u-0.5);
        if (tier<0.5) { lateral = -7.13+1.016*place+0.31*(u-0.5); }
        if (tier>2.5) { lateral -= 0.813*tier; }
        var left: f32 = 0.0;
        var rightZ: f32 = 56.0;
        for (var n: i32 = 0; n<14; n++) {
            var m: f32 = (left+rightZ)*0.5;
            if (contour(vec2f(lateral,m)).x > tier) { rightZ = m; } else { left = m; }
        }
        r = 0.028+0.027*b+0.0049*tier;
        center = vec3f(lateral,0.12-0.37*tier+1.51*r,rightZ);
        axis = vec3f(0.0,1.0,0.0);
        yaw = phase;
    }
    var right: vec3f = normalize(cross(axis,vec3f(sin(yaw),0.0,cos(yaw))));
    var front: vec3f = cross(right,axis);
    if (pixel.x<1.0) { return vec4f(center,key); }
    if (pixel.x<2.0) { return vec4f(right,r); }
    if (pixel.x<3.0) { return vec4f(axis,1.174*r); }
    return vec4f(front,r);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
