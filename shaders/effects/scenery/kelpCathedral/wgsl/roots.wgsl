// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    surge: f32,
    altitude: f32,
    sunrays: f32,
    kelpGlow: f32,
    clarity: f32,
    school: f32,
    plankton: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var cellTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
const SURF_Y: f32 = 9.4;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }
fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}
fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(
        mix(hash21(vec2i(i)), hash21(vec2i(i + vec2f(1.0, 0.0))), u.x),
        mix(hash21(vec2i(i + vec2f(0.0, 1.0))), hash21(vec2i(i + vec2f(1.0, 1.0))), u.x),
        u.y
    );
}

// Seamless integer-periodic Y noise
fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(vec2i(vec2f(i.x, y0))), hash21(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hash21(vec2i(vec2f(i.x, y1))), hash21(vec2i(vec2f(i.x + 1.0, y1))), u.x),
        u.y
    );
}

fn phase() -> f32 { return TAU*fract(uniforms.time); }
fn shiftZ() -> f32 { return PERIOD_Z*fract(uniforms.travel); }
fn reefCenterX(z: f32) -> f32 {
    var a: f32 = z*0.2617993878;
    return 0.67*sin(a)-0.391*cos(2.0*a+0.5)+0.11*sin(3.0*a);
}
fn bedUV(p: vec2f, scroll: f32) -> vec2f {
    return vec2f(167.5,0.5)+21.0*(p+vec2f(0.0,scroll));
}
fn bedCell(lower: vec2f) -> vec2i {
    var extent: vec2f = vec2f(336.0,504.0);
    return vec2i(lower-extent*floor(lower/extent));
}
fn evalReefHeight(p: vec2f, scroll: f32) -> f32 {
    var q: vec2f = bedUV(p,scroll);
    var f: vec2f = fract(q);
    var s: vec4f = textureLoad(cellTex,bedCell(floor(q)),0);
    return mix(mix(s.x,s.y,f.x),mix(s.z,s.w,f.x),f.y);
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

fn diveZ(z: f32) -> f32 {
    return z/sqrt(1.0+(z/24.0)*(z/24.0));
}

fn rootDepth(z: f32) -> f32 {
    if (!rigChanged()) { return wrapMod(z-shiftZ()+3.3,24.0)-3.3; }
    var eyeZ: f32 = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),5.0).z;
    eyeZ = diveZ(eyeZ);
    return wrapMod(z-shiftZ()-eyeZ+3.3,24.0)-3.3+eyeZ;
}

// Anchor the holdfasts in the same bilinear patch as the visible reef.
fn draw(pixel: vec2f) -> vec4f {
    var id: i32 = i32(pixel.x);
    var seed: f32 = f32(id);
    var a: f32 = hash21(vec2i(vec2f(seed,31.0)));
    var b: f32 = hash21(vec2i(vec2f(seed,91.0)));
    var c: f32 = hash21(vec2i(vec2f(seed,123.0)));
    var d: f32 = hash21(vec2i(vec2f(seed,217.0)));
    if (pixel.y>3.0) { return vec4f(a,b,c,d); }
    if (pixel.y>2.0) {
        var side: f32 = f32(id%2)*2.0-1.0;
        var z: f32 = 1.5*f32(id/6)+0.071+1.367*a;
        var r: f32 = f32((id%6)/2);
        var x: f32 = reefCenterX(z)+(0.71+1.631*r+1.291*b)*side;
        var width: f32 = (0.41+0.66*c)*(0.54+0.461*smoothstep(1.17,2.59,abs(x-reefCenterX(z))));
        var y: f32 = evalReefHeight(vec2f(x,z),0.0)-0.111*width;
        return vec4f(x,y,rootDepth(z),width);
    }
    if (pixel.y>1.0) { return vec4f(a,b,c,d); }
    var side: f32 = f32(id%2)*2.0-1.0;
    var z: f32 = (f32(id/4)+0.5)*2.4+1.411*(a-0.5)+0.67*f32((id%4)/2);
    var r: f32 = 3.191+1.631*f32((id%4)/2)+1.131*(b-0.5);
    var top: f32 = 7.99+1.179*c;
    if (id>=40) {
        z = (f32((id-40)/2)+0.5)*3.0+1.711*(a-0.5);
        r = 1.91+1.13*b;
    }
    var x: f32 = reefCenterX(z)+r*side;
    var y: f32 = evalReefHeight(vec2f(x,z),0.0)-0.091;
    if (id>=40) { top = y+1.131+0.921*c; }
    var dz: f32 = rootDepth(z);
    return vec4f(x,y,dz,top);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
