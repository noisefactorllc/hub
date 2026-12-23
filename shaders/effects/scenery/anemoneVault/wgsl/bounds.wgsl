// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    curl: f32,
    pulse: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }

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

fn vaultAxes() -> mat3x3f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var pitch: f32 = -0.117+0.037*(uniforms.approach-0.5);
    var yaw: f32 = 0.121+0.081*sin(t+0.352);
    var roll: f32 = 0.021*cos(2.0*t+0.21);
    var forward: vec3f = vec3f(-sin(yaw)*cos(pitch),-sin(pitch),cos(yaw)*cos(pitch));
    var right: vec3f = vec3f(cos(yaw),0.0,sin(yaw));
    var up: vec3f = cross(forward,right);
    return mat3x3f(cos(roll)*right+sin(roll)*up,cos(roll)*up-sin(roll)*right,forward);
}

fn camera() -> vec3f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var eye: vec3f = vec3f(0.721*(uniforms.travel-0.5)+0.13*cos(t),0.626+0.610*uniforms.altitude+0.097*sin(2.0*t),1.71*(uniforms.approach-0.5));
    if (rigChanged()) {
        let axes = vaultAxes();
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],1.85);
    }
    return eye;
}

// Intersect a scan plane with the articulated fibers. The bottom half
// is viewed from the reflected eye. Store the tangent for subrow coverage.
// Compress grazing angles into the same rows used by the moving lamp grid.
fn slopeOf(row: f32) -> f32 {
    if (!rigChanged()) { return row/128.0-0.5; }
    var s = row/128.0-1.0;
    return s/(1.0-abs(s));
}
fn rowOf(slope: f32) -> f32 {
    if (!rigChanged()) { return (slope+0.5)*128.0; }
    return (slope/(1.0+abs(slope))+1.0)*128.0;
}
fn lampAxis(eye: vec3f) -> vec2f {
    if (!rigChanged() || eye.z<4.5) { return vec2f(0.0,1.0); }
    var a = vaultAxes();
    return normalize(rigDirection(a[2],a[0],a[1],a[2]).xz+vec2f(0.0,0.00001));
}
fn lampFrame(p: vec3f, axis: vec2f) -> vec3f {
    return vec3f(p.x*axis.y-p.z*axis.x,p.y,p.x*axis.x+p.z*axis.y);
}

fn draw(pixel: vec2f) -> vec4f {
    var strand: i32 = i32(pixel.x);
    var eye: vec3f = camera();
    var row: f32 = pixel.y;
    if (row>=256.0) { row -= 256.0; eye.y = -eye.y; }
    var y: f32 = slopeOf(row);
    var axis = lampAxis(eye);
    var a: vec3f = lampFrame(textureLoad(poseTex,vec2i(0,strand),0).xyz-eye,axis);
    var tip: vec3f = lampFrame(textureLoad(poseTex,vec2i(64,strand),0).xyz-eye,axis);
    var b: vec3f = tip;
    var dy: f32 = y-tip.y/tip.z;
    if (dy< -0.061*max(1.0,3.5/tip.z) || y>a.y/a.z+0.018) { return vec4f(99.0,0.0,0.0,0.0); }
    var i: i32 = 0;
    for (var j: i32 = 32; j>=1; j = j/2) {
        var p: vec3f = lampFrame(textureLoad(poseTex,vec2i(i+j,strand),0).xyz-eye,axis);
        if (p.y>p.z*y) { a = p; i += j; }
        else { b = p; }
    }
    var high: vec2f = a.xy/a.z;
    var low: vec2f = b.xy/b.z;
    var inv: f32 = 1.0/max(0.00001,high.y-low.y);
    var tangent: f32 = (high.x-low.x)*inv;
    var f: f32 = sat((y-low.y)*inv);
    var z: f32 = 1.0/mix(1.0/b.z,1.0/a.z,f);
    var x: f32 = low.x+(y-low.y)*tangent;
    if (dy<0.0) { x = low.x; tangent = 0.0; }
    return vec4f(x,tangent,z,dy);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
