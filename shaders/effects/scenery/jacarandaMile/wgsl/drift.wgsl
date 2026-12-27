// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    flowers: f32,
    breeze: f32,
    sunlight: f32,
    petals: f32,
    wetness: f32,
    lamps: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn season() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn street(z: f32) -> f32 {
    var a: f32 = 6.28318530718 * fract(z / 40.0);
    return 0.78 * sin(a - 0.17) + 0.14 * cos(a * 2.0 + 1.271);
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

fn authoredEye() -> vec3f {
    var z: f32 = 40.0*fract(uniforms.travel);
    return vec3f(street(z)-0.711+1.291*(uniforms.approach-0.5),0.974+0.966*uniforms.altitude+0.039*sin(4.0*season()),z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    var eye: vec3f = rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.11);
    // Follow the grade below the kerb and clear the balconies on a lateral crane.
    var grade: f32 = 0.201+12.21*smoothstep(5.81,8.31,abs(eye.x));
    var lift: f32 = max(0.0,0.91-abs(eye.y-grade));
    eye.y = max(eye.y,grade)+lift*lift/3.64;
    eye.z = 40.0*fract(eye.z/40.0);
    return eye;
}
fn draw(pixel: vec2f) -> vec4f {
    var id: f32 = floor(pixel.x);
    var seed: f32 = hashCell(vec2i(vec2f(id,3.0)));
    var randomZ: f32 = hashCell(vec2i(vec2f(id,181.0)));
    var cycle: f32 = 2.0+floor(4.0*hashCell(vec2i(vec2f(id,51.0))));
    var life: f32 = fract(seed+fract(uniforms.time)*cycle);
    var angle: f32 = 6.28318531*life;
    var sway: f32 = season()*3.0+11.7*seed;
    var z: f32 = 40.0*randomZ+0.481*cos(sway)+0.417*sin(angle*2.0);
    var x: f32 = 9.7*(hashCell(vec2i(vec2f(id,41.0)))-0.5)+street(z);
    x += 0.317*cos(angle*2.0)+uniforms.breeze*(1.7*life+0.617*sin(sway+angle));
    var y: f32 = 4.71-4.591*life+0.143*sin(angle*3.0+sway);
    var eye: vec3f = camera();
    var dz: f32 = 40.0*fract((z-eye.z+3.0)/40.0)-3.0;
    var alpha: f32 = smoothstep(0.0,0.11,life)*(1.0-smoothstep(0.87,1.0,life));
    // The reverse view can see the adjacent period of the same flight.
    // Retain its full life envelope until the ray selects that period.
    if (!rigChanged()) { alpha *= smoothstep(0.41,1.3,dz)*(1.0-smoothstep(22.0,34.0,dz)); }
    return vec4f(x-eye.x,y-eye.y,dz,alpha);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
