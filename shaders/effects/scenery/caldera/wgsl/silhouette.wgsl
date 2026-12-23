// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    eruption: f32,
    wind: f32,
    charge: f32,
    river: f32,
    shimmer: f32,
    embers: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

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

fn openArc() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var moveBy: f32 = length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
}
fn rimEye() -> vec3f {
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.178*(uniforms.travel-0.5)+0.026*sin(phase),0.244+0.057*(uniforms.altitude-0.5),0.147*(uniforms.approach-0.5));
}
fn station() -> vec3f {
    if (!rigChanged()) { return rimEye(); }
    return rigOrigin(rimEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.0);
}
// One depth coordinate serves both the vent plane and the full panorama.
fn depthAxis(d: vec3f, turn: f32) -> f32 {
    return mix(max(0.0001,d.z),max(0.00001,length(d.xz)),turn);
}
fn distanceScale(eye: vec3f) -> f32 {
    return 1.0+max(0.0,eye.y-0.4)*2.5;
}
fn horizonGrid(turn: f32) -> vec3f {
    var baseEye: vec3f = rimEye();
    var k: f32 = mix(1.0/(1.0-baseEye.z),0.001,turn);
    var spread: f32 = mix(1.0,3.14159265359/atan2(703.5*k/493.0,1.0),turn);
    return vec3f(baseEye.x*(1.0-turn),k,spread);
}
fn radialRay(x: f32, turn: f32) -> vec2f {
    var chart: vec3f = horizonGrid(turn);
    var phi: f32 = atan2((x-chart.x)*chart.y,1.0)*chart.z;
    return vec2f(sin(phi),cos(phi));
}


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

fn fbm(p: vec2f) -> f32 {
    var q: vec2f = p;
    var a: f32 = 0.52;
    var h: f32 = 0.0;
    for (var i: i32 = 0; i<5; i++) {
        h += a*noise2(q);
        q = vec2f(1.72*q.x-1.13*q.y,1.13*q.x+1.72*q.y)+vec2f(3.75);
        a *= 0.5;
    }
    return h;
}

fn sat(a: f32) -> f32 {
    return clamp(a,0.0,1.0);
}

fn sq(x: f32) -> f32 {
    return x*x;
}

fn unit(a: f32) -> vec2f {
    return vec2f(cos(a),sin(a));
}

fn ink(d: f32, aa: f32) -> f32 {
    return 1.0-smoothstep(-aa,aa,d);
}

fn glow(r: f32, s: f32) -> f32 {
    return 1.0/(1.0+sq(r/s));
}


fn draw(pixel: vec2f) -> vec4f {
    var x: f32 = (pixel.x-704.0)/493.0;
    var turn: f32 = openArc();
    if (turn>0.0) {
        var axis: vec2f = radialRay(x,turn);
        x = mix(x,atan2(axis.x,axis.y),turn);
    }
    var k: f32 = floor(pixel.y);
    var w: vec2f = vec2f((x-0.121*(uniforms.travel-0.5))*(3.7+0.917*k)+0.079*uniforms.travel*k,17.34*k);
    var jag: f32 = fbm(w);
    var peak: f32 = 0.116+0.071*jag-0.033*k+0.013*fbm(w*7.11);
    if (abs(x)>2.87) {
        var other: vec2f = w-vec2f(sign(x)*6.28318530718*(3.7+0.917*k),0.0);
        var grain: f32 = fbm(other);
        var join: f32 = 0.5*smoothstep(2.87,3.14159265,abs(x));
        peak = mix(peak,0.116+0.071*grain-0.033*k+0.013*fbm(other*7.11),join);
        jag = mix(jag,grain,join);
    }
    return vec4f(peak,jag,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
