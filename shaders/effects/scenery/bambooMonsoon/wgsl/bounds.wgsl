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
@group(0) @binding(1) var stemTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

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


// Project a conservative screen-space rectangle for both the eye and
// its reflection. The same bounds work at every film aspect and pitch.
fn projectBox(p: vec3f, r: f32) -> vec2f {
    var q: vec2f = p.xy+vec2f(r);
    var ratio: vec2f = q/max(vec2f(0.025),vec2f(p.z)-sign(q)*r);
    return clamp(ratio*vec2f(0.3125,0.45)+vec2f(0.5),vec2f(0.0),vec2f(0.99999));
}
fn draw(pixel: vec2f) -> vec4f {
    var id: i32 = i32(pixel.x);
    var eye: vec3f = camera(TAU*fract(uniforms.time));
    if (i32(pixel.y)%2==1) { eye.y = -eye.y; }
    var a: vec4f = textureLoad(stemTex,vec2i(id,0),0)-vec4f(eye,0.0);
    var b: vec4f = textureLoad(stemTex,vec2i(id,1),0)-vec4f(eye,0.0);
    if (pixel.y>2.0) {
        a = textureLoad(stemTex,vec2i(id,2),0)-vec4f(eye,0.0);
        b = a;
        b.y += 0.52;
    }
    // A reflected eye needs the vertical reflection before projection.
    // Apply it to both the coarse boxes and the cane tangent planes.
    if (rigChanged()) {
        let axes = transpose(groveFrame(TAU*fract(uniforms.time)));
        if (i32(pixel.y)%2==1) { a.y = -a.y; b.y = -b.y; }
        a = vec4f(axes*a.xyz,a.w);
        b = vec4f(axes*b.xyz,b.w);
    }
    if (a.w<0.01 || max(a.z+a.w,b.z+b.w)<0.0) { return vec4f(72.0,48.0,-1.0,-1.0); }
    var pad: f32 = 0.012;
    var lo: vec2f = min(projectBox(a.xyz,-a.w-pad),projectBox(b.xyz,-b.w-pad));
    var hi: vec2f = max(projectBox(a.xyz,a.w+pad),projectBox(b.xyz,b.w+pad));
    // At a crossing of the near plane, project the entire box. The
    // closest endpoint alone need not be the extremum in either axis.
    if (min(a.z-a.w,b.z-b.w)<0.04) {
        var mn: vec2f = min(a.xy-vec2f(a.w+pad),b.xy-vec2f(b.w+pad));
        var mx: vec2f = max(a.xy+vec2f(a.w+pad),b.xy+vec2f(b.w+pad));
        var farZ: f32 = max(a.z+a.w,b.z+b.w)+pad;
        lo = projectBox(vec3f(mn,farZ),0.0)*step(vec2f(0.0),mn);
        hi = mix(projectBox(vec3f(mx,farZ),0.0),vec2f(0.99999),step(vec2f(0.0),mx));
    }
    return floor(vec4f(lo,hi)*vec4f(72.0,48.0,72.0,48.0));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
