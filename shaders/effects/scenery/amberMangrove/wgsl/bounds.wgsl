// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    canopy: f32,
    ripples: f32,
    mist: f32,
    tannin: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var branchTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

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

fn lagoonCenterX(z: f32) -> f32 {
    var a: f32 = z*TAU/PERIOD_Z;
    return 1.13*sin(a)-0.38*cos(2.0*a+0.5)+0.086*cos(3.0*a-0.71);
}

fn boat() -> vec3f {
    var t: f32 = fract(uniforms.time)*TAU;
    var z: f32 = fract(uniforms.travel)*PERIOD_Z;
    var x: f32 = lagoonCenterX(z)+(uniforms.drift-0.5)*0.86+0.065*sin(t);
    var h: f32 = 1.24+(uniforms.altitude-0.5)*0.62+0.022*cos(2.0*t);
    return vec3f(x,h,z);
}

fn lagoonBasis() -> mat3x3f {
    var eye: vec3f = boat();
    var look: vec3f = vec3f(lagoonCenterX(eye.z+10.4),2.14+(uniforms.altitude-0.5)*0.24,eye.z+12.0);
    var front: vec3f = normalize(look-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),front));
    return mat3x3f(right,cross(front,right),front);
}
fn lagoonEye() -> vec3f {
    var eye: vec3f = boat();
    if (rigChanged()) {
        let axes = lagoonBasis();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],3.2);
    }
    return eye;
}
fn lagoonFrame() -> mat3x3f {
    let a = lagoonBasis();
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
    var eye: vec3f = lagoonEye();
    var row: i32 = 2*(i32(pixel.y)/2);
    if (i32(pixel.y)%2==1) { eye.y = -eye.y; }
    var a: vec4f = textureLoad(branchTex,vec2i(id,row),0)-vec4f(eye,0.0);
    var b: vec4f = textureLoad(branchTex,vec2i(id,row+1),0)-vec4f(eye,0.0);
    // Cull in the same basis as the ray walk. Reflect the displacement
    // before projection so the two eyes use the same tile coordinates.
    if (rigChanged()) {
        let axes = transpose(lagoonFrame());
        if (eye.y<0.0) { a.y = -a.y; b.y = -b.y; }
        a = vec4f(axes*a.xyz,a.w);
        b = vec4f(axes*b.xyz,b.w);
    }
    if (max(a.z+a.w,b.z+b.w)<0.0) { return vec4f(72.0,48.0,-1.0,-1.0); }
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
