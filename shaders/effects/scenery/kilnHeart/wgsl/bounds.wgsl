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
    incline: f32,
    lift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;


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

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn shotEye() -> vec3f {
    return vec3f(2.717*(uniforms.travel-0.5),2.719+0.93*(uniforms.altitude-0.5),2.19*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    var origin: vec3f = shotEye();
    if (!rigChanged()) { return origin; }
    var shift: vec3f = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),5.7);
    var span: vec3f = vec3f(2.22,4.13,7.3)-origin;
    if (shift.x<0.0) { span.x = origin.x+2.22; }
    if (shift.y<0.0) { span.y = origin.y-1.45; }
    if (shift.z<0.0) { span.z = origin.z+9.3; }
    var scaled: vec3f = shift/span;
    return origin+shift/sqrt(vec3f(1.0)+scaled*scaled);
}
fn sun() -> vec3f { return vec3f(-0.213,1.0,0.171); }
fn projectSun(p: vec3f) -> vec2f {
    return (p.xz-p.y*sun().xz-vec2f(0.0,14.31))/12.0;
}
// Tight projected hull rectangles for both direct and shadow rays.
fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.y);
    var p: vec3f = textureLoad(poseTex,vec2i(0,i),0).xyz;
    var a: vec4f = textureLoad(poseTex,vec2i(1,i),0);
    var b: vec4f = textureLoad(poseTex,vec2i(2,i),0);
    var c: vec4f = textureLoad(poseTex,vec2i(3,i),0);
    var lo: vec2f = vec2f(71.0);
    var hi: vec2f = vec2f(-71.0);
    if (pixel.x<1.0 && rigChanged()) {
        // A box crossing the eye plane can span the entire folded projection.
        if (abs(p.z-camera().z)<=abs(a.z)*a.w+abs(b.z)*b.w+abs(c.z)*c.w) {
            return vec4f(-1.0,-1.0,1.0,1.0);
        }
    }
    for (var j: i32 = 0; j<8; j++) {
        var signCorner: vec3f = vec3f(f32(j%2),f32((j/2)%2),f32(j/4))*2.0-vec3f(1.0);
        var world: vec3f = p+signCorner.x*a.xyz*a.w+signCorner.y*b.xyz*b.w+signCorner.z*c.xyz*c.w;
        var q: vec3f = world-camera();
        var s: vec2f = q.xy/(abs(q.xy)+vec2f(max(0.001,abs(q.z))));
        if (pixel.x>1.0) { s = projectSun(world); }
        lo = min(s,lo);
        hi = max(s,hi);
    }
    return vec4f(lo-vec2f(0.00031),hi+vec2f(0.00031));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
