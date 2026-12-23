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
    pitch: f32,
    heat: f32,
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

// Store the local frame and the surface key once per solid.
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var g: f32 = floor(pixel.y/19.0);
    var j: f32 = floor(pixel.y)-g*19.0;
    var seed: f32 = hashCell(vec2i(vec2f(g,17.0)));
    var a: f32 = hashCell(vec2i(vec2f(g,j)));
    var b: f32 = hashCell(vec2i(vec2f(g,j+23.0)));
    var c: f32 = hashCell(vec2i(vec2f(g,j+45.0)));
    var side: f32 = 1.0-4.0*fract(g*0.5);
    var key: f32 = a;

    // The foundry's first two tripods frame the river. Stagger the far bank.
    var z: f32 = 9.6+g*3.86;
    var x: f32 = side*(3.9+0.57*seed*z);
    if (g == 0.0) { x = -2.16; z = 8.42; }
    if (g == 1.0) { x = 4.39; z = 15.86; }
    if (g > 1.0) { z = 44.0+seed*13.0; x = (g-7.0)*6.7+2.7*(seed-0.5); }
    var r: f32 = 2.24+1.31*seed;
    if (g == 0.0) { r = 3.51; }
    if (g > 1.0) { r *= 0.73; }
    var hub: vec3f = vec3f(x,r*1.38+0.26,z);
    var yaw: f32 = 0.06+seed*0.16;
    var direction: vec3f = vec3f(0.0,1.0,0.0);
    var center: vec3f = hub;
    var extent: vec3f = r*vec3f(1.0,1.0,0.26);
    key = t*(1.0+floor(seed*2.0))+seed*6.28+0.051;
    if (j > 0.0) {
        var top: vec3f = hub+vec3f(0.09,0.0,0.38);
        var k: f32 = j-1.0;
        var layer: f32 = floor(k/3.0);
        var a0: f32 = 2.0943951*(k-layer*3.0)+0.4;
        var a1: f32 = a0+2.0943951;
        var leg: vec3f = vec3f(0.362*r*cos(a0),-top.y-0.55,0.34*r*sin(a0));
        var nextLeg: vec3f = vec3f(0.362*r*cos(a1),-top.y-0.55,0.34*r*sin(a1));
        var p0: vec3f = top+leg;
        var p1: vec3f = top;
        var width: f32 = 0.062;
        if (layer > 0.0) {
            var sectionT: f32 = 0.12+layer*0.132;
            p0 = top+leg*sectionT;
            p1 = top+nextLeg*(sectionT+0.11);
            width = 0.015;
        }
        // Deck and collar under the spindle. The other crossbars stay open.
        if (j == 18.0) {
            p0 = top-vec3f(0.0,0.76,0.0);
            p1 = top+vec3f(0.0,0.15,0.0);
            width = 0.225;
        }
        center = (p0+p1)*0.5;
        direction = p1-p0;
        extent = vec3f(width,length(direction)*0.5+0.038,width);
        key = -1.0;
    }
    var axis: vec3f = normalize(direction);
    var right: vec3f = normalize(cross(axis,vec3f(sin(yaw),0.0,cos(yaw))));
    var front: vec3f = cross(right,axis);
    if (pixel.x < 1.0) { return vec4f(center,key); }
    if (pixel.x < 2.0) { return vec4f(right,extent.x); }
    if (pixel.x < 3.0) { return vec4f(axis,extent.y); }
    return vec4f(front,extent.z);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
