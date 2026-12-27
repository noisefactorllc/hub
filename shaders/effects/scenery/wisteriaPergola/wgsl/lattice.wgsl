// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    blossom: f32,
    sunbeams: f32,
    breeze: f32,
    moss: f32,
    petals: f32,
    drift: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }

// Only integral row names come through here. Division followed by
// fract can round a row down by one after the walk wraps.
fn wrap(z: f32) -> f32 { return z-24.0*floor((z+0.5)/24.0); }
@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
fn walk() -> f32 {
    if (!rigChanged()) { return 24.0*fract(uniforms.travel); }
    var advance: f32 = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5).z;
    return 24.0*fract(uniforms.travel+advance/24.0);
}

fn bendX(z: f32) -> f32 {
    var a: f32 = z*0.2617993878;
    return 1.117*sin(a)-0.351*cos(2.0*a+0.45);
}

// Sections of the frame, braces, split rails, climbing lianas and trunks.
// A bay follows the chord through two consecutive path stations.
fn liana(side: f32, z: f32, a: f32, h: f32, start: f32) -> vec3f {
    var angle: f32 = 1.737*h+0.37*sin(h*3.117+a)+start;
    var r: f32 = 0.156+0.021*sin(h*4.11+a);
    return vec3f(bendX(z)+side*2.18+r*cos(angle),h,z-walk()+r*sin(angle));
}

fn draw(pixel: vec2f) -> vec4f {
    var layer: f32 = floor(pixel.y/48.0);
    var j: f32 = floor(pixel.y)-layer*48.0;
    var z: f32 = 3.0*(floor(walk()/3.0)+layer);
    var side: f32 = 1.0-4.0*fract(j*0.5);
    var a: f32 = hashCell(vec2i(vec2f(wrap(z),side)));
    var b: f32 = hashCell(vec2i(vec2f(wrap(z)+1.0,j)));
    var p: vec3f = vec3f(bendX(z),0.0,z-walk());
    var q: vec3f = vec3f(bendX(z+3.0),0.0,z+3.0-walk());
    var lo: vec3f = p+vec3f(side*2.18,-0.17,0.0);
    var hi: vec3f = lo+vec3f(0.0,3.37,0.0);
    var r: vec2f = vec2f(0.123);
    var kind: f32 = 0.0;
    if (j>=2.0 && j<4.0) {
        lo = p+vec3f(2.18*side,2.091,0.0);
        hi = p+vec3f(1.16*side,3.109,0.0);
        r = vec2f(0.077,0.061);
        kind = 1.0;
    } else if (j>=4.0 && j<6.0) {
        lo = p+vec3f(-2.491,3.087,0.063*side);
        hi = p+vec3f(2.491,3.087,0.063*side);
        r = vec2f(0.061,0.093);
        kind = 1.0;
    } else if (j>=6.0 && j<11.0) {
        var off: vec3f = vec3f((j-8.0)*1.09,3.197,0.0);
        lo = p+off;
        hi = q+off;
        r = vec2f(0.065,0.073);
        kind = 1.0;
    } else if (j>=11.0 && j<15.0) {
        var off: vec3f = vec3f(side*2.193,0.84+0.811*step(13.0,j),0.0);
        lo = p+off;
        hi = q+off;
        r = vec2f(0.049,0.057);
        kind = 1.0;
    } else if (j>=15.0 && j<18.0) {
        var dz: f32 = 0.75*(j-14.0);
        var mid: vec3f = mix(p,q,dz/3.0);
        lo = mid+vec3f(-2.39,3.267,0.0);
        hi = mid+vec3f(2.39,3.267,0.0);
        r = vec2f(0.037,0.041);
        kind = 1.0;
    } else if (j>=18.0 && j<42.0) {
        var h: f32 = floor((j-18.0)/2.0)*0.262;
        lo = liana(side,z,a,h-0.023,a*7.1);
        hi = liana(side,z,a,h+0.285,a*7.1);
        r = vec2f(0.023+0.011*b+0.009*(1.0-h/3.1));
        kind = 2.0;
    } else if (j>=42.0) {
        var dz: f32 = 0.5*(j-42.0)+0.47*b;
        lo = p+vec3f(side*(3.09+3.31*b),-0.03,dz);
        hi = lo+vec3f(1.41*(a-0.5),5.73+3.9*b,1.19*(b-0.5));
        r = vec2f(0.081+0.17*sq(a));
        kind = 3.0;
    }
    var along: vec3f = normalize(hi-lo);
    var right: vec3f = vec3f(1.0,0.0,0.0);
    if (abs(along.y)<0.98) { right = normalize(cross(along,vec3f(0.0,1.0,0.0))); }
    var outwards: vec3f = normalize(cross(right,along));
    right = cross(along,outwards);
    if (pixel.x<1.0) { return vec4f(0.5*(lo+hi),kind); }
    if (pixel.x<2.0) { return vec4f(right,r.x); }
    if (pixel.x<3.0) { return vec4f(outwards,r.y); }
    return vec4f(along,0.5*length(hi-lo)+0.009);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
