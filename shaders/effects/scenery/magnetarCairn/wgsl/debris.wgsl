// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    umbra: f32,
    storm: f32,
    corona: f32,
    current: f32,
    flux: f32,
    lift: f32,
    mercury: f32,
    roughness: f32,
    dustfall: f32,
    focus: f32,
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

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }
// A meander whose wavelength increases down-valley.
fn bend(z: f32) -> f32 {
    var arm: f32 = 1.417-0.411*exp(-sq((z-4.79)*1.161))+0.233*sin(2.49*z+0.78);
    var curve: f32 = 1.579*cos(0.951*z+0.511)+0.973*cos(0.417*z+0.417);
    return mix(arm,curve,smoothstep(4.879,7.271,z));
}

fn channel(p: vec2f) -> vec2f {
    var width: f32 = 1.011+0.131*cos(1.427*p.y)+0.12*sin(p.y*0.43)+0.022*p.y;
    return vec2f(p.x-bend(p.y),width);
}

// Magnetic poles bind the wet basalt pools to their spike clusters.
fn poleSite(k: i32) -> vec2f {
    if (k == 1) { return vec2f(4.73,7.17); }
    if (k == 2) { return vec2f(-6.935,10.754); }
    if (k == 3) { return vec2f(5.5,15.693); }
    if (k == 4) { return vec2f(-6.37,6.17); }
    if (k == 5) { return vec2f(2.613,11.12); }
    return vec2f(-1.477,5.793);
}

fn basin(x: vec2f) -> f32 {
    var depth: f32 = 4.0;
    for (var i: i32 = 0; i<6; i++) {
        var q: vec2f = (x-poleSite(i))*vec2f(1.21,1.771);
        depth = min(depth,dot(q,q));
    }
    return depth;
}
fn crag(id: i32, t: f32) -> vec4f {
    var s: f32 = f32(id);
    var split: f32 = 0.72+0.66*uniforms.lift;
    var index: f32 = floor(s/3.0);
    var layer: f32 = s-3.0*index;
    var anchor: vec3f = vec3f(-7.733,0.0,17.93);
    var size: f32 = 1.0;
    if (index == 1.0) { anchor = vec3f(-8.617,0.0,39.88); size = 0.487; }
    if (index == 2.0) { anchor = vec3f(-1.33,0.0,51.3); size = 0.281; }
    if (index == 3.0) { anchor = vec3f(-16.71,0.0,60.13); size = 0.35; }
    if (index == 4.0) { anchor = vec3f(29.04,0.0,65.39); size = 0.35; }
    var x: f32 = (0.067+0.093*layer)*sin(t+2.71*s);
    var h: f32 = 2.033+0.139*sin(t*2.0+index)+layer*(2.101+0.139*layer+0.58*(split-0.77));
    var r: f32 = 1.391+1.051*layer;
    return vec4f(anchor+size*vec3f(x,h,0.317*cos(t+2.27*s)),r*size);
}

// A single table holds the moving solids and their conservative extents.
// Streams of liquid beads advance by whole bead spacings each cycle.
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var i: i32 = i32(floor(pixel.y));
    var s: f32 = f32(i);
    var a: f32 = hashCell(vec2i(vec2f(s,9.0)));
    var b: f32 = hashCell(vec2i(vec2f(s,12.0)));
    var c: f32 = hashCell(vec2i(vec2f(s,67.0)));
    if (i < 15) { return crag(i,t); }
    if (i == 15) { return vec4f(-2.461,0.459,3.671,0.711); }
    if (i == 16) { return vec4f(-1.411,0.153,2.713,0.491); }
    if (i == 17) { return vec4f(-7.22,0.51,8.73,1.09); }
    if (i == 18) { return vec4f(4.74,0.34,5.14,1.06); }
    if (i < 144) {
        var z: f32 = 2.89+sq(b)*18.61;
        var x: f32 = (2.0*a-1.0)*(1.046*z);
        var line: vec2f = channel(vec2f(x,z));
        var r: f32 = (0.103+sq(c)*0.516)*smoothstep(0.0,0.657,abs(line.x)-line.y);
        return vec4f(x,0.313+0.063*c,z,r);
    }
    if (i < 288) {
        var k: f32 = floor((s-144.0)/48.0);
        var slab: vec4f = crag(i32(k),t);
        var az: f32 = a*6.2831853+0.226*sin(t*2.0+c*49.0);
        var rad: f32 = (0.68+0.715*b)*slab.w;
        var h: f32 = slab.y+slab.w*0.37*(0.35+1.73*cos(az*8.0+t+c*21.0));
        var scale: f32 = 0.023+0.169*sq(c)*sq(c);
        return vec4f(slab.x+rad*cos(az),h,slab.z+rad*sin(az),scale);
    }
    if (i < 384) {
        var clump: i32 = (i-288)/16;
        var site: vec2f = poleSite(clump);
        var ring: f32 = f32((i-288)%16);
        var rad: f32 = sqrt(ring)*0.169;
        var az: f32 = ring*2.39996+0.31*a+f32(clump);
        var q: vec2f = rad*vec2f(cos(az),0.787*sin(az));
        var tall: f32 = (1.043-rad)*(0.633+0.437*c+0.151*cos(3.0*t+5.0*a));
        if (clump==0) { tall *= 1.211; }
        return vec4f(site.x+q.x,0.413+tall*0.197,site.y+q.y,tall);
    }
    if (i>=528) {
        var f: f32 = s-528.0;
        var z: f32 = 2.451+14.71*b*b;
        var side: f32 = 1.0-4.0*fract(f*0.5);
        var x: f32 = bend(z);
        x += side*(channel(vec2f(x,z)).y+0.231*(c-0.5));
        var h: f32 = 0.261+0.391*pow(a,4.0)+0.073*sin(t*2.0+f*7.1);
        return vec4f(x,h,z,0.016+0.041*sq(c));
    }
    var g: f32 = floor((s-384.0)/48.0);
    var r: f32 = (s-384.0)-g*48.0;
    var u: f32 = fract(r/48.0+fract(uniforms.time));
    var z: f32 = 3.371+21.31*(0.439*u+0.561*u*u);
    var theta: f32 = 0.537*z+g*1.723+0.296*sin(2.0*t+g);
    var arc: f32 = 0.487*(z-4.7)-0.711+0.197*cos(t);
    var x: f32 = 2.281+0.613*cos(arc)+0.183*z*sin(0.473*z);
    var h: f32 = 1.373+(0.537+0.471*uniforms.current)*cos(arc-0.017)+0.137*cos(0.73*z+2.0*t);
    var scale: f32 = (0.017+0.101*sq(a))*(0.811+0.189*sin(t+b*6.28));
    if (g>0.5) {
        z += 3.97;
        x = 0.337*bend(z)+(1.137+0.219*z)*cos(theta)+3.317*(g-1.527);
        h = 0.741+(0.971+1.311*uniforms.current)*(0.482+0.468*sin(theta+0.074*z));
        scale *= 0.711;
    } else {
        scale *= 1.0+0.451*exp(-sq((z-5.11)*0.391));
    }
    scale *= smoothstep(0.0,0.091,u)*(1.0-smoothstep(0.72,1.0,u));
    return vec4f(x,h,z,scale);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
