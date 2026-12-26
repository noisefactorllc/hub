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
    wind: f32,
    ember: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var grainsTex: texture_2d<f32>;

fn sq(a: f32) -> f32 { return a*a; }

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
    if (!rigChanged()) { return 1.0; }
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
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.823*(uniforms.travel-0.5)+0.127*sin(phase),0.933+0.274*uniforms.altitude+0.21*sq(uniforms.approach),1.071*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    return rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
}


// Bound each kernel and its wind-driven awn in camera slope space.
// The projected convex hull includes the tip even when the rachis folds.
fn draw(pixel: vec2f) -> vec4f {
    var j: i32 = i32(pixel.x)*3;
    var head: i32 = i32(pixel.y);
    var eye: vec3f = camera();
    var root: vec4f = textureLoad(grainsTex,vec2i(j,head),0);
    var a: vec3f = rigFrame(root.xyz-eye);
    var b: vec3f = textureLoad(grainsTex,vec2i(j+1,head),0).xyz-eye;
    var c: vec3f = b;
    if (head<12 || head>=68) { c = textureLoad(grainsTex,vec2i(j+2,head),0).xyz-eye; }
    b = rigFrame(b);
    c = rigFrame(c);
    var z: f32 = min(a.z,min(b.z,c.z));
    var pad: f32 = max(0.00076,root.w);
    if (rigChanged()) { pad *= max(1.0,1.0/rigFov()); }
    if (z<pad+0.004) { return vec4f(-100.0,-100.0,100.0,100.0); }
    var lo: vec2f = min(a.xy/a.z,min(b.xy/b.z,c.xy/c.z));
    var hi: vec2f = max(a.xy/a.z,max(b.xy/b.z,c.xy/c.z));
    var diff: vec2f = (vec2f(1.0)+max(abs(lo),abs(hi)))*(0.0042+pad/(z-pad));
    if (rigChanged()) { diff += vec2f(0.012); }
    return vec4f(lo-diff,hi+diff);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
