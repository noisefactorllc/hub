// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    lamps: f32,
    wetness: f32,
    twilight: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var loomTex: texture_2d<f32>;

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

fn rigFrame(p: vec3f) -> vec3f {
    if (!rigChanged()) { return p; }
    return (viewMatrix[0].xyz*p.x + viewMatrix[1].xyz*p.y - viewMatrix[2].xyz*p.z)*vec3f(1.0/rigFov(),1.0/rigFov(),-1.0);
}

fn authoredEye() -> vec3f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    return vec3f(0.16*(uniforms.travel-0.5)+0.071*sin(2.0*t),1.46+0.33*(uniforms.altitude-0.5)+0.038*sin(3.0*t),0.681*(uniforms.approach-0.5)-0.521);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),3.2);
}

fn draw(pixel: vec2f) -> vec4f {
    var k: i32 = i32(floor(pixel.x));
    var y: i32 = i32(floor(pixel.y));
    var sheet: i32 = y/6;
    var row: i32 = y-sheet*6;
    var eye: vec3f = camera();
    var lo: vec2f = vec2f(99.0);
    var hi: vec2f = vec2f(-99.0);
    var lower: vec3f = vec3f(1e6);
    var upper: vec3f = vec3f(-1e6);
    for (var i: i32 = 0; i < 5; i++) {
        for (var j: i32 = 0; j < 5; j++) {
            var p: vec3f = textureLoad(loomTex,vec2i(4*k+i,25*sheet+4*row+j),0).xyz-eye;
            p = rigFrame(p);
            lower = min(lower,p);
            upper = max(upper,p);
            if (p.z<=0.0001) { continue; }
            var h: vec2f = p.xy/p.z;
            lo = min(lo,h);
            hi = max(hi,h);
        }
    }
    // A patch entirely behind the eye cannot contribute. For one
    // crossing the eye plane, keep only the slopes its hull can reach.
    if (upper.z<=0.0) { return vec4f(99.0,99.0,-99.0,-99.0); }
    if (lower.z<=0.0001) {
        lo = min(lower.xy/upper.z,lower.xy*1e6);
        hi = max(upper.xy/upper.z,upper.xy*1e6);
    }
    return vec4f(lo,hi);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
