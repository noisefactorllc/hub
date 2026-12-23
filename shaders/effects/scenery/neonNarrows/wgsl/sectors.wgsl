// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    neon: f32,
    windows: f32,
    vapor: f32,
    traffic: f32,
    rain: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var blocksTex: texture_2d<f32>;

// The view is constant during traversal. Evaluate it once per ray.
var<private> moved: bool;
var<private> camPhase: f32;
var<private> baseEye: vec3f;

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn camera() -> vec3f {
    var t: f32 = camPhase;
    return vec3f(1.397*(uniforms.travel-0.5)+0.143*sin(2.0*t),1.921+1.064*uniforms.altitude+0.079*sin(t),1.217*(uniforms.approach-0.5));
}

// Each word holds a conservative list of facades for a horizontal fan of rays.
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

fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = camPhase;
    var tall: f32 = 1.0-smoothstep(0.63,1.57,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.271);
    p = turn(p,0.069+0.021*sin(t)+0.011*sin(3.0*t));
    var yz: vec2f = turn(vec2f(p.y,1.018-0.249*tall),0.121+0.118*uniforms.altitude+0.013*sin(2.0*t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),-0.063*(uniforms.travel-0.5)+0.039*sin(t)+0.113*tall);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// The program view turns about a level frame at the heading of the shot.
// The tilt and the roll of the shot belong to the film.
fn level(ray: vec3f) -> mat3x3f {
    var right: vec3f = normalize(vec3f(ray.z,0.0,-ray.x));
    return mat3x3f(right,vec3f(0.0,1.0,0.0),vec3f(-right.z,0.0,right.x));
}

fn station() -> vec3f {
    var eye: vec3f = baseEye;
    if (moved) {
        var axes: mat3x3f = level(viewRay(vec2f(0.5)));
        eye = rigOrigin(eye,axes[0],axes[1],axes[2],6.0);
    }
    return eye;
}

fn draw(pixel: vec2f) -> vec4f {
    moved = rigChanged();
    camPhase = tau();
    baseEye = camera();
    var left: f32 = (floor(pixel.x)-256.0)/192.0;
    var right: f32 = left+1.0/192.0;
    if (pixel.x < 1.0) { left = -20.0; }
    if (pixel.x > 511.0) { right = 20.0; }
    var eye: vec3f = station();
    var mask: vec4f = vec4f(0.0);
    var page: i32 = i32(pixel.y);
    var ahead: f32 = 1.0;
    if (moved) {
        // Rows 0 and 1 look ahead, 2 and 3 back. Rows 4 to 7 hold the half
        // of the city behind such a ray, for an eye that stands beyond it.
        var way: i32 = page/2;
        page = page%2;
        if (way == 1 || way == 2) { eye = vec3f(eye.xy,-eye.z); }
        if (way > 1) { ahead = -1.0; }
        if (pixel.x < 1.0) { left = -20000.0; }
        if (pixel.x > 511.0) { right = 20000.0; }
        if (way == 4) {
            // Row 8 tells whether the eye stands in a tower.
            for (var i: i32 = 0; i < 192; i++) {
                var box: vec4f = textureLoad(blocksTex,vec2i(0,i),0);
                var info: vec4f = textureLoad(blocksTex,vec2i(1,i),0);
                if (abs(eye.x-box.x) < box.z && abs(abs(eye.z)-box.y) < box.w && eye.y < info.x) { return vec4f(1.0); }
            }
            return vec4f(0.0);
        }
    } else if (page > 1) { return vec4f(0.0); }
    for (var k: i32 = 0; k < 4; k++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j < 24; j++) {
            var i: i32 = page*96+k*24+j;
            var box: vec4f = textureLoad(blocksTex,vec2i(0,i),0);
            var q: vec2f = box.xy-eye.xz;
            var slack: f32 = 0.021*q.y;
            if (moved) {
                q.y *= ahead;
                slack = 0.021*abs(q.y)+0.01;
                if (q.y+box.w < 0.0) { continue; }
            }
            if (q.x+box.z < left*q.y-abs(left)*box.w-slack) { continue; }
            if (q.x-box.z > right*q.y+abs(right)*box.w+slack) { continue; }
            bits = bits | (1u << u32(j));
        }
        mask[k] = f32(bits);
    }
    return mask;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
