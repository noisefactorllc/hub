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

fn station(k: f32, side: f32) -> vec4f {
    var id: f32 = wrapMod(k,4.0);
    var seed: f32 = hash21(vec2i(floor((vec2f(id+6.0,side))*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
    var a: f32 = 0.75+0.21*seed;
    var z: f32 = (k+0.921+0.13*seed+0.11*side)*6.0;
    var offset: f32 = 1.69+0.11*seed;
    var plinth: f32 = -0.031;
    if (fract(k)>0.1) {
        offset = 1.97+0.18*seed;
        a = 0.624+0.091*seed;
        plinth = 0.019;
    }
    return vec4f(pathX(z)+side*offset,0.081*sin(z*TAU/12.0)+plinth,z,a);
}

// Share every lantern's base and scale between the eye and its mirror.
fn draw(pixel: vec2f) -> vec4f {
    var key: f32 = floor(camera(TAU*fract(uniforms.time)).z/6.0-4.0*lookBack(TAU*fract(uniforms.time)))-2.0;
    return station(key+0.5*floor(pixel.x),2.0*floor(pixel.y)-1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
