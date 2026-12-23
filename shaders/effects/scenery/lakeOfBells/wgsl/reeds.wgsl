// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    dawn: f32,
    patina: f32,
    mist: f32,
    rings: f32,
    ripples: f32,
    petals: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedsTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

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

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn camera() -> vec3f {
    var t: f32 = clockPhase();
    return vec3f((uniforms.travel-0.5)*1.72,0.638+0.29*(uniforms.altitude-0.5)+0.033*sin(3.0*t),1.96*(uniforms.approach-0.5));
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var upright: f32 = 1.0-smoothstep(0.6,1.48,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = turn((uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.16),0.014*sin(2.0*t));
    var yz: vec2f = turn(vec2f(p.y,0.989+0.028*upright),-0.096-0.068*upright+0.016*cos(2.0*t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.084*(uniforms.travel-0.5)-0.205*upright+0.014*sin(t));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
// Yaw defines the axes of the valley. The small pitch and roll
// still belong to the camera on board.
fn heading(forward: vec3f) -> vec3f {
    return normalize(vec3f(forward.x,0.0,forward.z));
}
fn station(eye: vec3f) -> vec3f {
    if (!rigChanged()) { return eye; }
    var ahead: vec3f = heading(viewRay(vec2f(0.5)));
    return rigOrigin(eye,vec3f(ahead.z,0.0,-ahead.x),vec3f(0.0,1.0,0.0),ahead,4.2);
}

fn sunway() -> vec3f {
    return normalize(vec3f(-0.367,0.142+0.168*uniforms.dawn,1.0));
}

// Project conservative bounds into slope bins for both the eye and
// its mirror. An RGBA32F texel stores independent exact integer masks.
fn draw(pixel: vec2f) -> vec4f {
    var eye: vec3f = station(camera());
    var lo: vec2f = floor(pixel)/vec2f(32.0,64.0)-vec2f(2.0,0.0);
    var hi: vec2f = lo+vec2f(0.03125,0.015625);
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane<4; lane++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<20; j++) {
            var i: i32 = 20*lane+j;
            var body: vec4f = textureLoad(bedsTex,vec2i(0,i),0);
            var wing: vec4f = textureLoad(bedsTex,vec2i(1,i),0);
            var r: f32 = max(body.w*1.289,0.233*abs(wing.w));
            var h: f32 = max(0.027+1.29*wing.y+1.57*wing.z,0.016+0.411*abs(wing.w));
            var low: vec2f = vec2f(body.x-eye.x,eye.y)-vec2f(r,h);
            var high: vec2f = vec2f(body.x-eye.x,eye.y)+vec2f(r,h);
            var nearZ: f32 = max(0.0,body.z-eye.z-r);
            var farZ: f32 = body.z-eye.z+r;
            var left: vec2f = min(lo*nearZ,lo*farZ);
            var right: vec2f = max(hi*nearZ,hi*farZ);
            if (high.x>=left.x && high.y>=left.y && low.x<=right.x && low.y<=right.y) {
                bits = bits | (1u<<u32(j));
            }
        }
        words[lane] = f32(bits);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
