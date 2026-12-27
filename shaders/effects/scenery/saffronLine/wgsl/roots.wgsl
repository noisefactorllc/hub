// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    curve: f32,
    snowline: f32,
    sunburst: f32,
    gold: f32,
    windage: f32,
    needles: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var cutTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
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

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
fn saffronView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn lineZ() -> f32 {
    if (!rigChanged()) { return 48.0*fract(uniforms.travel); }
    var advance: f32 = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0).z;
    return 48.0*fract(uniforms.travel+advance/48.0);
}
fn curveX(z: f32) -> f32 {
    return 0.0043*z*z*(0.58+0.89*uniforms.curve);
}

fn saw(p: f32, size: f32) -> f32 { return p-floor(p/size)*size; }

fn slopeData(x: f32, z: f32) -> vec4f {
    var g: vec2f = vec2f(clamp(x/0.047+271.5,0.0,638.99),16.0*(z+lineZ())-0.5);
    var f: vec2f = fract(g);
    var y: i32 = i32(saw(floor(g.y),768.0));
    var a: vec2i = vec2i(i32(g.x),y);
    var b: vec2i = vec2i(i32(g.x),(y+1)%768);
    var c: vec4f = mix(textureLoad(cutTex,a,0),textureLoad(cutTex,a+vec2i(1,0),0),f.x);
    var d: vec4f = mix(textureLoad(cutTex,b,0),textureLoad(cutTex,b+vec2i(1,0),0),f.x);
    return mix(c,d,f.y);
}

// Store tree axes once. Trees wrap well beyond the far fog bank and
// fall behind the eye before being recycled.
fn draw(pixel: vec2f) -> vec4f {
    var id: i32 = i32(floor(pixel.y));
    var row: i32 = id/24;
    var k: f32 = f32(id%24);
    var seed: f32 = hashCell(vec2i(vec2f(k,f32(row))));
    var age: f32 = hashCell(vec2i(vec2f(k+11.0,f32(row))));
    var a: f32 = 2.0*k+0.19+1.51*age;
    var x: f32 = 2.876+seed*1.482;
    var h: f32 = 2.51+4.16*age;
    if (row == 1) { x = 4.651+seed*2.308; h *= 1.57; }
    if (row == 2) {
        x = -2.638-2.076*seed;
        h = 1.32+2.73*age;
        if (id%8 == 1) {
            x = -3.14;
            h = 7.413;
            a = 2.0*k+1.63;
        }
    }
    if (row == 3) { x = -6.711-5.03*seed; h = 3.76+2.18*age; }
    var z: f32 = saw(a-lineZ()+2.26,48.0)-2.26;
    var y: f32 = slopeData(x,z).x-0.207;
    return vec4f(curveX(z)+x,y,z,h);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
