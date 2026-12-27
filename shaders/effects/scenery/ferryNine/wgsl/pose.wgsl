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
    traffic: f32,
    wave: f32,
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




// Tangent and position on the same closed crossing drive the boats
// and the wakes they leave in the shared wave field.
fn crossing(k: f32, phase: f32) -> vec4f {
    var shift: f32 = 0.84*(uniforms.traffic-0.5);
    var a: f32 = phase*(1.0+step(0.5,k))+2.73*k-0.71+shift;
    var radius: vec2f = vec2f(6.82+2.06*k,4.13);
    var root: vec2f = vec2f(-1.2,18.75);
    if (k == 1.0) { root = vec2f(-12.4,32.6); }
    if (k == 2.0) { root = vec2f(6.1,43.4); }
    var spot: vec2f = root-radius*vec2f(sin(a),cos(a));
    var tangent: vec2f = normalize(radius*vec2f(-cos(a),sin(a)));
    return vec4f(spot,tangent);
}

// Store all solids in one basis atlas for camera, reflection and solar rays.
fn solid(x: f32, p: vec3f, u: vec3f, v: vec3f, halfSize: vec3f, key: f32) -> vec4f {
    if (x < 1.0) { return vec4f(p,key); }
    if (x < 2.0) { return vec4f(u,halfSize.x); }
    if (x < 3.0) { return vec4f(v,halfSize.y); }
    return vec4f(cross(u,v),halfSize.z);
}
fn harbor(p: vec3f) -> vec3f {
    return vec3f(0.851024*p.x-0.525126*p.z,p.y,15.94+0.525126*p.x+0.851024*p.z);
}
fn beam(x: f32, a: vec3f, b: vec3f, section: vec2f, key: f32) -> vec4f {
    var c: vec3f = harbor(a);
    var d: vec3f = harbor(b);
    var v: vec3f = normalize(d-c);
    var up: vec3f = vec3f(0.0,1.0,0.0);
    if (abs(v.y) > 0.95) { up = vec3f(-0.525126,0.0,0.851024); }
    return solid(x,0.5*(c+d),normalize(cross(v,up)),v,vec3f(section.x,0.5*length(d-c)+0.006,section.y),key);
}
fn arch(s: f32) -> f32 { return 6.03+8.89*(1.0-sq(s/22.4)); }
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var g: f32 = floor(pixel.y/12.0);
    var j: f32 = floor(pixel.y)-g*12.0;
    var x: f32 = pixel.x;
    var hand: f32 = 1.0-4.0*fract(0.5*j);
    var up: vec3f = vec3f(0.0,1.0,0.0);
    var along: vec3f = normalize(vec3f(0.851024,0.0,0.525126));
    if (g < 16.0) {
        var u: f32 = (g-8.0)*2.8;
        var b: f32 = u+2.8;
        var z: f32 = hand*2.17;
        var h: f32 = arch(u);
        var e: f32 = arch(b);
        if (j < 1.0) { return solid(x,harbor(vec3f(u+1.4,7.21,0.0)),along,up,vec3f(1.403,0.129,2.39),0.0); }
        if (j < 2.0) { return beam(x,vec3f(u,6.81,-2.35),vec3f(u,6.81,2.35),vec2f(0.088,0.30),1.0); }
        if (j < 4.0) { return beam(x,vec3f(u,h,z),vec3f(b,e,z),vec2f(0.182,0.17),2.0); }
        if (j < 6.0) { return beam(x,vec3f(u,h+1.48,z),vec3f(b,e+1.48,z),vec2f(0.158,0.149),2.0); }
        if (j < 8.0) { return beam(x,vec3f(u,h,z),vec3f(b,e+1.48,z),vec2f(0.077,0.074),1.0); }
        if (j < 10.0) { return beam(x,vec3f(u,min(6.64,h),z),vec3f(u,max(h+1.48,7.49),z),vec2f(0.08,0.097),1.0); }
        return beam(x,vec3f(u,6.85,z),vec3f(b,6.85,z),vec2f(0.079,0.28),0.5);
    }
    if (g < 24.0) {
        // Row of top cross ties, bottom stringers and diagonal bracing.
        var u: f32 = (g-20.0)*5.6+floor(j/6.0)*2.8;
        var r: f32 = j-6.0*floor(j/6.0);
        if (r < 2.0) { return beam(x,vec3f(u,arch(u)+1.48,hand*2.17),vec3f(u+2.8,arch(u+2.8),hand*2.17),vec2f(0.069,0.059),1.0); }
        if (r < 4.0) { return beam(x,vec3f(u,7.0,hand*0.806),vec3f(u+2.8,7.0,hand*0.806),vec2f(0.079,0.137),0.5); }
        if (r < 5.0) { return beam(x,vec3f(u,arch(u)+1.48,-2.17),vec3f(u,arch(u)+1.48,2.17),vec2f(0.09,0.093),1.0); }
        return beam(x,vec3f(u,6.69,-2.16),vec3f(u+2.8,6.69,2.16),vec2f(0.057,0.054),1.0);
    }
    if (g < 26.0) {
        var end: f32 = (g-24.5)*2.0;
        var u: f32 = 22.4*end;
        var z: f32 = hand*2.32;
        if (j < 2.0) { return solid(x,harbor(vec3f(u,4.45,z)),along,up,vec3f(0.94,5.02,0.78),2.5); }
        if (j < 4.0) { return solid(x,harbor(vec3f(u,9.68,z)),along,up,vec3f(0.836,0.216,0.667),2.6); }
        if (j < 6.0) { return solid(x,harbor(vec3f(u,0.64,z)),along,up,vec3f(1.31,0.82,1.11),2.5); }
        if (j < 7.0) { return solid(x,harbor(vec3f(u+end*34.0,7.02,0.0)),along,up,vec3f(34.07,0.26,2.28),0.0); }
        if (j < 8.0) { return beam(x,vec3f(u,6.41,-2.57),vec3f(u,6.41,2.57),vec2f(0.33,0.24),0.5); }
        return solid(x,harbor(vec3f(u+end*(7.3+8.9*floor((j-8.0)/2.0)),3.1,z)),along,up,vec3f(0.44,3.87,0.43),2.5);
    }
    if (g >= 34.0) {
        var lamp: f32 = floor(j/4.0);
        var item: f32 = j-lamp*4.0;
        var pier: vec3f = vec3f(-2.11,0.555,3.42)+vec3f(-0.633622,0.0,0.773643)*(9.12+5.23*lamp);
        if (item < 1.0) { return solid(x,pier+up*1.16,along,up,vec3f(0.038,1.16,0.038),6.0); }
        if (item < 2.0) { return solid(x,pier+up*0.311,along,up,vec3f(0.093,0.311,0.093),6.0); }
        if (item < 3.0) { return solid(x,pier+up*2.39,along,up,vec3f(0.078,0.097,0.078),7.5); }
        return solid(x,pier+up*2.509,along,up,vec3f(0.121,0.034,0.121),6.0);
    }
    if (g >= 32.0) {
        // Cantilevered bones of the near shore abutment.
        var z: f32 = (g-32.5)*4.34;
        var u: f32 = -14.0;
        if (j < 1.0) { return beam(x,vec3f(u,2.31,z),vec3f(u+8.4,6.78,z),vec2f(0.219,0.349),0.25); }
        if (j < 2.0) { return beam(x,vec3f(u,3.16,z),vec3f(u+8.4,6.86,z),vec2f(0.126,0.095),1.0); }
        var bay: f32 = floor((j-2.0)*0.5);
        var a: f32 = u+1.4*bay;
        var rise: f32 = 2.35+0.745*bay;
        if (hand > 0.0) { return beam(x,vec3f(a,rise,z),vec3f(a,6.94,z),vec2f(0.124,0.11),1.0); }
        return beam(x,vec3f(a,6.94,z),vec3f(a+1.4,rise+0.745,z),vec2f(0.075,0.058),1.0);
    }
    var k: f32 = floor((g-26.0)*0.5);
    var item: f32 = j+12.0*2.0*fract(g*0.5);
    var route: vec4f = crossing(k,t);
    var fwd: vec3f = vec3f(route.z,0.0,route.w);
    var side: vec3f = cross(fwd,up);
    var roll: f32 = 0.044*uniforms.wave*sin(5.0*t+3.2*k);
    up = up*cos(roll)+side*sin(roll);
    var hub: vec3f = vec3f(route.x,0.041+0.079*uniforms.wave*sin(3.0*t+4.37*k),route.y);
    var scale: f32 = 1.0-0.092*k;
    var p: vec3f = vec3f(0.0,0.19,0.0);
    var size: vec3f = vec3f(3.28,0.454,1.06);
    var key: f32 = 3.0;
    if (item == 1.0) { p.y = 0.68; size = vec3f(3.19,0.061,1.09); key = 5.0; }
    if (item == 2.0) { p.y = 1.013; size = vec3f(2.35,0.284,0.879); key = 4.0; }
    if (item == 3.0) { p.y = 1.331; size = vec3f(2.87,0.057,1.064); key = 5.0; }
    if (item == 4.0) { p.y = 1.634; size = vec3f(1.82,0.254,0.761); key = 4.0; }
    if (item == 5.0) { p.y = 1.907; size = vec3f(2.23,0.051,0.947); key = 5.0; }
    if (item == 6.0) { p = vec3f(1.19,2.144,0.0); size = vec3f(0.54,0.204,0.72); key = 4.5; }
    if (item == 7.0) { p = vec3f(1.19,2.396,0.0); size = vec3f(0.65,0.052,0.795); key = 6.0; }
    if (item == 8.0) { p = vec3f(-0.7,2.17,0.0); size = vec3f(0.204,0.27,0.21); key = 6.5; }
    if (item == 9.0) { p = vec3f(0.02,2.41,0.0); size = vec3f(0.021,0.61,0.021); key = 5.0; }
    if (item == 10.0) { p = vec3f(0.02,2.764,0.0); size = vec3f(0.019,0.028,0.34); key = 6.0; }
    if (item == 11.0) { p = vec3f(0.02,3.045,0.0); size = vec3f(0.049,0.046,0.05); key = 7.0; }
    if (item >= 12.0 && item < 20.0) {
        p = vec3f(1.72*(floor((item-12.0)*0.5)-1.5),1.015,hand*0.908);
        size = vec3f(0.024,0.32,0.024);
        key = 5.0;
    }
    if (item >= 20.0 && item < 22.0) {
        p = vec3f(0.0,0.91,hand*1.035);
        size = vec3f(2.56,0.027,0.019);
        key = 6.0;
    }
    if (item >= 22.0) {
        p = vec3f(1.72,2.21,hand*0.746);
        size = vec3f(0.04,0.044,0.04);
        key = 8.5+hand*0.5;
    }
    return solid(x,hub+scale*(p.x*fwd+p.y*up+p.z*cross(fwd,up)),fwd,up,size*scale,key);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
