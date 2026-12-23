// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    canopy: f32,
    sunbeams: f32,
    leaves: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var branchTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 32.0;

fn trail(z: f32) -> f32 {
    var a: f32 = z*TAU/PERIOD_Z;
    return 1.66*sin(a-0.16)-0.691*cos(2.0*a+0.62)+0.236*cos(3.0*a+0.74);
}
fn walker() -> vec3f {
    var z: f32 = PERIOD_Z*fract(uniforms.travel);
    var t: f32 = TAU*fract(uniforms.time);
    var x: f32 = trail(z)+1.18*(uniforms.drift-0.5)+0.045*sin(2.0*t);
    return vec3f(x,1.371+0.051*cos(3.0*t)+0.67*(uniforms.altitude-0.5),z);
}
fn viewRay(uv: vec2f) -> vec3f {
    var eye: vec3f = walker();
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/max(1.0,min(uniforms.resolution.y,1.24*uniforms.resolution.x));
    var f: vec3f = normalize(vec3f(trail(eye.z+7.7)-eye.x,0.044+0.17*(uniforms.altitude-0.5),8.94));
    var r: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),f));
    return normalize(f*0.935+r*film.x+cross(f,r)*film.y);
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = walker();
    if (rigChanged()) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],5.0);
    }
    return eye;
}

// The axes of the image tiles. The shot counts them along the trail, a free
// view along its own film.
fn lens() -> mat3x3f {
    if (!rigChanged()) { return mat3x3f(1.0,0.0,0.0,0.0,1.0,0.0,0.0,0.0,1.0); }
    var eye: vec3f = walker();
    var f: vec3f = normalize(vec3f(trail(eye.z+7.7)-eye.x,0.044+0.17*(uniforms.altitude-0.5),8.94));
    var r: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),f));
    var axes: mat3x3f = level(viewRay(vec2f(0.5)));
    return mat3x3f(rigDirection(r,axes[0],axes[1],axes[2]),rigDirection(cross(f,r),axes[0],axes[1],axes[2]),
        rigDirection(f,axes[0],axes[1],axes[2]));
}

fn inLens(v: vec3f) -> vec3f {
    var axes: mat3x3f = lens();
    return vec3f(dot(v,axes[0]),dot(v,axes[1]),dot(v,axes[2]));
}

// Share of the tiles per unit of slope, so they just cover the film.
fn spread() -> vec2f {
    if (!rigChanged()) { return vec2f(0.3125,0.45); }
    return vec2f(0.915)*max(1.0,min(uniforms.resolution.y,1.24*uniforms.resolution.x))/(uniforms.resolution*rigFov());
}

// For a free eye the grove goes on to both sides, in half strips of 17.59 m.
// Four of them stand around the eye. Even ones lie to the right of a trail.
fn stripOf(groupId: i32) -> f32 { return floor(station().x/17.59-0.5)-1.0+f32(groupId%4); }

fn shiftOf(groupId: i32) -> f32 {
    if (!rigChanged()) { return 0.0; }
    return 35.18*floor((stripOf(groupId)+1.0)*0.5);
}

fn bearing(id: i32) -> bool {
    var s: i32 = id%64;
    if (s<32) { return s==3 || (s>=8 && (s-8)%3>0); }
    return s%8>=3;
}
fn extent(id: i32) -> f32 {
    if (id%64>=32) { return 1.19; }
    return 0.785;
}
// Bound the entire limb including the leaf cluster at its tip.
@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

fn projectBox(p: vec3f, r: f32) -> vec2f {
    var q: vec2f = p.xy+vec2f(r);
    var ratio: vec2f = q/max(vec2f(0.025),vec2f(p.z)-sign(q)*r);
    return clamp(ratio*spread()+vec2f(0.5),vec2f(0.0),vec2f(0.99999));
}
fn draw(pixel: vec2f) -> vec4f {
    var id: i32 = i32(pixel.x)+1536*i32(pixel.y);
    if (id>=3072 && !rigChanged()) { return vec4f(64.0,44.0,-1.0,-1.0); }
    var eye: vec3f = station()-vec3f(shiftOf(id/64),0.0,0.0);
    var a: vec4f = textureLoad(branchTex,vec2i(id%1536,(id/1536)*2+0),0)-vec4f(eye,0.0);
    var b: vec4f = textureLoad(branchTex,vec2i(id%1536,(id/1536)*2+1),0)-vec4f(eye,0.0);
    if (rigChanged()) {
        a = vec4f(inLens(a.xyz),a.w);
        b = vec4f(inLens(b.xyz),b.w);
    }
    var full: f32 = b.w;
    if (bearing(id)) { full = extent(id); }
    if (max(a.z+a.w,b.z+full)<0.0) { return vec4f(64.0,44.0,-1.0,-1.0); }
    var pad: f32 = 0.012;
    var canopyY: f32 = full*0.56;
    if (rigChanged()) { canopyY = full; }
    var lowTip: vec3f = b.xyz+vec3f(0.0,full-max(b.w,canopyY),0.0);
    var highTip: vec3f = b.xyz-vec3f(0.0,full-max(b.w,canopyY),0.0);
    var lo: vec2f = min(projectBox(a.xyz,-a.w-pad),projectBox(lowTip,-full-pad));
    var hi: vec2f = max(projectBox(a.xyz,a.w+pad),projectBox(highTip,full+pad));
    b.w = full;
    // At a crossing of the near plane, project the entire box. The
    // closest endpoint alone need not be the extremum in either axis.
    if (min(a.z-a.w,b.z-b.w)<0.04) {
        var mn: vec2f = min(a.xy-vec2f(a.w+pad),b.xy-vec2f(b.w+pad));
        var mx: vec2f = max(a.xy+vec2f(a.w+pad),b.xy+vec2f(b.w+pad));
        var farZ: f32 = max(a.z+a.w,b.z+b.w)+pad;
        lo = projectBox(vec3f(mn,farZ),0.0)*step(vec2f(0.0),mn);
        hi = mix(projectBox(vec3f(mx,farZ),0.0),vec2f(0.99999),step(vec2f(0.0),mx));
    }
    return floor(vec4f(lo,hi)*vec4f(64.0,44.0,64.0,44.0));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
