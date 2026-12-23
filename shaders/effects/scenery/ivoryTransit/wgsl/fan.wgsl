// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sundial: f32,
    moon: f32,
    brine: f32,
    polish: f32,
    encounter: f32,
    exposureLevel: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var profileTex: texture_2d<f32>;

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

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn mile() -> f32 { return 144.0*fract(uniforms.time); }
fn camera() -> vec3f {
    var t: f32 = phase();
    return vec3f(0.51*(uniforms.travel-0.5)+0.087*sin(4.0*t),1.473+0.57*(uniforms.altitude-0.5)+0.029*sin(8.0*t),mile());
}

// Keep the observation car and train in railway coordinates.
// Only the eye and its angular culling table follow the rig.
fn heading(t: f32) -> vec3f {
    var angle: f32 = -0.406-0.105*(uniforms.travel-0.5)+0.079*sin(t);
    return vec3f(-sin(angle),0.0,cos(angle));
}
fn carriageEye() -> vec3f {
    var eye: vec3f = camera();
    if (!rigChanged()) { return eye; }
    var ahead: vec3f = heading(phase());
    var right: vec3f = vec3f(ahead.z,0.0,-ahead.x);
    return rigOrigin(eye,right,vec3f(0.0,1.0,0.0),ahead,2.4);
}

// Project constant extrusion bounds into the cross-section of
// the guideway. Inflate each by the maximum angular error of the bin.
fn draw(pixel: vec2f) -> vec4f {
    var eye: vec2f = carriageEye().xy;
    var angle: f32 = (pixel.x/2048.0-0.5)*6.28318530718;
    var ray: vec2f = vec2f(sin(angle),-cos(angle));
    var side: vec2f = vec2f(-ray.y,ray.x);
    var mask: u32 = 0u;
    for (var k: i32 = 0; k<32; k++) {
        var shape: vec4f = textureLoad(profileTex,vec2i(k,0),0);
        var offset: vec2f = shape.xy-eye;
        var error: f32 = (length(offset)+length(shape.zw))*0.00165+0.00012;
        var nearSide: f32 = abs(dot(side,offset))-dot(abs(side),shape.zw);
        var ahead: f32 = dot(ray,offset)+dot(abs(ray),shape.zw);
        if (nearSide<=error && ahead>=-error) { mask |= 1u<<u32(k); }
    }
    return vec4f(f32(mask&65535u),f32(mask>>16u),0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
