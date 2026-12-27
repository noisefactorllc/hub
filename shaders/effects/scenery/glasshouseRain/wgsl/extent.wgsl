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
    humidity: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var gardenTex: texture_2d<f32>;

const BAY_Z: f32 = 3.2;
const PERIOD_Z: f32 = 9.6;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x) * 1597334677u) ^ (u32(p.y) * 3812015801u);
    h = (h ^ (h >> 16u)) * 2246822519u;
    h = (h ^ (h >> 13u)) * 3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(mix(hashCell(vec2i(i)), hashCell(vec2i(i + vec2f(1.0, 0.0))), f.x),
               mix(hashCell(vec2i(i + vec2f(0.0, 1.0))), hashCell(vec2i(i + vec2f(1.0))), f.x), f.y);
}

fn fbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.5;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a * noise2(p);
        p = vec2f(1.63 * p.x - 1.25 * p.y, 1.25 * p.x + 1.63 * p.y) + vec2f(8.31, 3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn turn(p: vec2f, a: f32) -> vec2f { return p * cos(a) + vec2f(-p.y, p.x) * sin(a); }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), f.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), f.x),
        f.y
    );
}

fn fbm4Z(q: vec2f, repY: f32) -> f32 {
    var v: f32 = 0.0;
    v += 0.500 * noise2Z(q, repY);
    v += 0.250 * noise2Z(q * 2.0 + vec2f(7.13, 3.0), repY * 2.0);
    v += 0.125 * noise2Z(q * 4.0 + vec2f(15.41, 7.0), repY * 4.0);
    v += 0.0625 * noise2Z(q * 8.0 + vec2f(29.83, 13.0), repY * 8.0);
    return v * 1.0666667;
}

const TAU: f32 = 6.28318530718;
const END_Z: f32 = 28.73;
fn bell(x: f32) -> f32 { return exp(-x*x); }

fn apseCrown(side: f32) -> vec3f {
    return vec3f(2.311*side,2.89-0.31*side,END_Z+PERIOD_Z*fract(uniforms.time)-1.61+0.28*side);
}

fn palmCrown(side: f32, b: f32) -> vec3f {
    var grove: f32 = hashCell(vec2i(vec2f(311.0,b+19.0*side)));
    var high: f32 = sin(2.094395*b+1.32*side);
    return vec3f(2.86+0.26*high,1.43-0.61*high,2.21+0.78*cos(2.094395*b+2.78*grove+side*1.76));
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

fn authoredEye(t: f32) -> vec3f {
    var stepBob: f32 = 0.028 * sin(4.0 * t);
    return vec3f(0.48 * (uniforms.travel - 0.5), 1.56 + 0.38 * (uniforms.altitude - 0.5) + stepBob, 1.6 * (uniforms.approach - 0.5) - 0.231 + 9.6 * fract(uniforms.time));
}
fn aisleOffset() -> vec3f {
    return rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.8);
}

fn vistaMotion() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var pan: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    return smoothstep(0.0,1.0,0.89*length(aisleOffset())+2.1*max(pan,roll)+abs(rigFov()-1.0));
}

// The walk follows the paved aisle between the planter walls. Ease
// into the gallery overhead and keep the eye inside the glass vault.
fn camera(t: f32) -> vec3f {
    var eye: vec3f = authoredEye(t);
    if (!rigChanged()) { return eye; }
    var drift: vec3f = aisleOffset();
    var x: f32 = drift.x/sqrt(1.0+drift.x*drift.x/0.9025);
    var down: f32 = min(0.0,drift.y);
    var up: f32 = max(0.0,drift.y);
    var span: f32 = max(0.0,abs(drift.z)-9.6);
    var z: f32 = sign(drift.z)*(min(abs(drift.z),9.6)+span/(1.0+span/4.4));
    var lift: f32 = up/sqrt(1.0+up*up/33.64)+down/(1.0-down/(eye.y-0.32));
    return eye+vec3f(x,lift,z);
}

fn viewRay(uv: vec2f, t: f32) -> vec3f {
    var film: vec2f = (uv - vec2f(0.5)) * uniforms.resolution / min(uniforms.resolution.y, uniforms.resolution.x * 1.24);
    if (rigChanged()) { film *= rigFov(); }
    var yz: vec2f = turn(vec2f(film.y, 0.914), -(0.109 - 0.03 * (uniforms.altitude - 0.5)));
    var xz: vec2f = turn(vec2f(film.x, yz.y), -0.06 * (uniforms.travel - 0.5));
    if (!rigChanged()) { return normalize(vec3f(xz.x, yz.x, xz.y)); }
    return rigDirection(normalize(vec3f(xz.x, yz.x, xz.y)),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}

// Project the side of the aisle onto the camera and mirrored camera.
// Ratio space stays continuous at the front of the bed.
fn projectGarden(p: vec3f, eye: vec3f) -> vec3f {
    var x: f32 = max(0.001,abs(p.x-eye.x));
    var z: f32 = abs(p.z-eye.z);
    var y: vec2f = vec2f(p.y-eye.y,p.y+eye.y);
    return vec3f(z/(4.0*x+z),vec2f(0.5)+0.5*y/(vec2f(2.0*x)+abs(y)));
}
fn projectRay(ray: vec3f) -> vec2f {
    var x: f32 = max(0.000001,abs(ray.x));
    return vec2f(abs(ray.z)/(4.0*x+abs(ray.z)),0.5+0.5*ray.y/(2.0*x+abs(ray.y)));
}

// Bound the whole quadratic sheet by its Bezier control hull, including
// the transverse curl. Only rays in both projected intervals can hit it.
fn draw(px: vec2f) -> vec4f {
    var eye: vec3f = camera(TAU*fract(uniforms.time));
    var ix: i32 = i32(px.x);
    var line: i32 = i32(px.y)/3;
    var y: i32 = 4*line;
    var root: vec4f = textureLoad(gardenTex,vec2i(ix,y),0);
    var axis: vec4f = textureLoad(gardenTex,vec2i(ix,y+1),0);
    var tangent: vec4f = textureLoad(gardenTex,vec2i(ix,y+2),0);
    var n: vec3f = textureLoad(gardenTex,vec2i(ix,y+3),0).xyz;
    var lo: vec3f = vec3f(1.0);
    var hi: vec3f = vec3f(0.0);
    var bay: f32 = floor(authoredEye(TAU*fract(uniforms.time)).z/BAY_Z)-11.0+f32(line/2);
    var sLo: vec2f = vec2f(1.0);
    var sHi: vec2f = vec2f(0.0);
    var clearance: f32 = 6.0;
    var widest: f32 = 0.0;
    var lower: vec2f = vec2f(100.0);
    var upper: vec2f = vec2f(-100.0);
    var pad: f32 = 0.121*vistaMotion();
    for (var k: i32 = 0; k < 3; k++) {
        var u: f32 = f32(k)*0.5;
        var center: vec3f = root.xyz+axis.xyz*(u*root.w)+n*(8.0*u*(1.0-u)*axis.w);
        for (var l: i32 = 0; l < 3; l++) {
            var s: f32 = f32(l)-1.0;
            var p: vec3f = center+tangent.w*(s*tangent.xyz+0.147*(1.0-2.0*s*s)*n);
            clearance = min(clearance,(p.x-eye.x)*sign(root.x));
            widest = max(widest,abs(p.x-eye.x));
            var spanZY: vec2f = vec2f(p.z-eye.z,p.y+eye.y);
            lower = min(lower,spanZY);
            upper = max(upper,spanZY);
            var sky: vec2f = vec2f((abs(p.x)-0.24*p.y+0.6)/6.0,(p.z+0.13*p.y-bay*BAY_Z+3.2)/PERIOD_Z);
            sLo = min(sLo,sky);
            sHi = max(sHi,sky);
            var f: vec3f = projectGarden(p,eye);
            lo = min(lo,f);
            hi = max(hi,f);
        }
    }
    // The absolute-depth projection folds at the eye. Enclose that fold
    // and the range of reflected origins displaced by the wet paving.
    if (clearance <= 0.001+pad) {
        lo = vec3f(0.0);
        hi = vec3f(1.0);
    } else if (pad > 0.0) {
        var nearX: f32 = clearance-pad;
        var farX: f32 = widest+pad;
        var nearZ: f32 = max(0.0,max(lower.x,-upper.x)-pad);
        var farZ: f32 = max(upper.x,-lower.x)+pad;
        lo.x = min(lo.x,nearZ/(4.0*farX+nearZ));
        hi.x = max(hi.x,farZ/(4.0*nearX+farZ));
        var y0: f32 = lower.y-pad;
        var y1: f32 = upper.y+pad;
        var x0: f32 = mix(nearX,farX,step(0.0,y0));
        var x1: f32 = mix(farX,nearX,step(0.0,y1));
        lo.z = min(lo.z,0.5+0.5*y0/(2.0*x0+abs(y0)));
        hi.z = max(hi.z,0.5+0.5*y1/(2.0*x1+abs(y1)));
    }
    if (i32(px.y)%3 == 2) { return vec4f(sLo.x,sHi.x,sLo.y,sHi.y); }
    if (i32(px.y)%3 == 0) { return vec4f(lo.x,hi.x,lo.y,hi.y); }
    return vec4f(lo.x,hi.x,lo.z,hi.z);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
