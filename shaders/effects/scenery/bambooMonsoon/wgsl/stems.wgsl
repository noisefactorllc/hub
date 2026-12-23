// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    rain: f32,
    lanterns: f32,
    mist: f32,
    wind: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var patchTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

fn pathX(z: f32) -> f32 {
    var a: f32 = z*(TAU/PERIOD_Z);
    return 0.807*sin(a+0.21)-0.339*cos(2.0*a+0.32)+0.16*sin(3.0*a-1.13);
}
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

fn trail(t: f32) -> vec3f {
    var z: f32 = fract(uniforms.time)*PERIOD_Z+1.46*(uniforms.approach-0.5);
    var bob: f32 = 0.026*sin(4.0*t);
    return vec3f(pathX(z)+0.63*(uniforms.travel-0.5),1.473+0.37*(uniforms.altitude-0.5)+bob,z);
}

fn groveAxes(t: f32) -> mat3x3f {
    var eye: vec3f = trail(t);
    var aim: vec3f = vec3f(pathX(eye.z+9.46),1.85+0.28*(uniforms.altitude-0.5),eye.z+9.46);
    var f: vec3f = normalize(aim-eye);
    var r: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),f));
    return mat3x3f(r,cross(f,r),f);
}

fn camera(t: f32) -> vec3f {
    var eye: vec3f = trail(t);
    if (rigChanged()) {
        let axes = groveAxes(t);
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],3.65);
    }
    return eye;
}

fn groveFrame(t: f32) -> mat3x3f {
    let a = groveAxes(t);
    return mat3x3f(rigDirection(a[0],a[0],a[1],a[2]),rigDirection(a[1],a[0],a[1],a[2]),rigDirection(a[2],a[0],a[1],a[2]));
}

fn lookBack(t: f32) -> f32 {
    if (!rigChanged()) { return 0.0; }
    return 0.5*(1.0-clamp(groveFrame(t)[2].z*1.06,-1.0,1.0));
}


fn heightAt(p: vec2f) -> f32 {
    var q: vec2f = vec2f(clamp(p.x*53.333333+319.5,0.0,638.999),clamp(wrapMod(p.y/0.025-0.5,960.0),0.0,959.9999));
    var c: vec4f = textureLoad(patchTex,vec2i(q),0);
    var f: vec2f = fract(q);
    return mix(mix(c.x,c.y,f.x),mix(c.z,c.w,f.x),f.y);
}

// Root fern crowns in the same displaced bed as the stones. The
// second pair of rows stores the base, radius, seed and arch height.
fn crownAt(id: i32, row: f32) -> vec4f {
    var z: f32 = floor(camera(TAU*fract(uniforms.time)).z*1.5-39.0*lookBack(TAU*fract(uniforms.time)))+f32(id/32-12);
    var key: vec2f = vec2f(f32(id%32-16),wrapMod(z,36.0));
    var a: f32 = hash21(vec2i(floor((key+vec2f(12.0,3.0))*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
    var b: f32 = hash21(vec2i(floor((key+vec2f(38.0,6.0))*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
    var root: vec2f = (vec2f(key.x,z)+vec2f(0.19)+vec2f(a,b)*0.62)/vec2f(1.38,1.5);
    var x: f32 = abs(root.x-pathX(root.y));
    if (x<1.682 || x>4.91 || b<0.062 || abs(root.x)>5.94) { return vec4f(0.0); }
    if (row>3.0) { return vec4f(key,a,b); }
    var radius: f32 = 0.247+0.335*a;
    return vec4f(root.x,heightAt(root),root.y,radius);
}

// A stand consists of multiple staggered rows on each side of the
// winding path. Store root, lean and tip once for every visibility pass.
fn draw(pixel: vec2f) -> vec4f {
    var id: i32 = i32(pixel.x);
    if (pixel.y>2.0) { return crownAt(id,pixel.y); }
    var station: i32 = id/32-4;
    var side: f32 = f32(2*(id%2)-1);
    var row: f32 = f32((id%32)/2);
    var t: f32 = TAU*fract(uniforms.time);
    var sector: f32 = floor(camera(t).z*2.0-55.0*lookBack(t))+f32(station);
    var key: vec2f = vec2f((1.0+row)*side,wrapMod(sector,48.0));
    var a: f32 = hash21(vec2i(floor((key)*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
    var b: f32 = hash21(vec2i(floor((key+vec2f(31.0,9.0))*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
    var c: f32 = hash21(vec2i(floor((key+vec2f(48.0,1.0))*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
    var z: f32 = (sector+0.092+0.816*a)*0.5;
    var x: f32 = pathX(z)+side*(2.82+row*0.452+0.38*b);
    var radius: f32 = 0.037+0.051*c;
    if (row<1.0 && b<0.39) { radius = 0.0; }
    if (pixel.y<1.0) { return vec4f(x,0.027,z,radius); }
    var gust: f32 = 0.27*uniforms.wind*sin(t+z*TAU/8.0+0.48*x);
    var lean: f32 = side*(0.32-0.963*a-0.59*b)+gust;
    var tipZ: f32 = z+(hash21(vec2i(floor((key+vec2f(9.0,18.0))*vec2f(71.0,83.0)+vec2f(4.0,3.0))))-0.49)*1.35+0.22*uniforms.wind*sin(t+8.0*c);
    return vec4f(x+lean,10.62,tipZ,0.53*radius);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
