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
@group(0) @binding(1) var rootsTex: texture_2d<f32>;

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
// Successive sockets share an endpoint. Each blade stores its own
// horizontal axis, rise, curvature, roll and transverse half width.
fn socket(root: vec4f, seed: vec4f, f: f32, side: f32, size: f32) -> vec3f {
    var t: f32 = phase();
    var a: f32 = t+5.13*seed.w+3.19*f;
    var b: f32 = 2.0*t+4.71*f+TAU*seed.x;
    var swell: vec2f = vec2f(0.97*sin(a)+0.37*cos(b),0.73*cos(a)-0.271*sin(b));
    var bias: vec2f = vec2f(-side*(0.211+0.291*seed.z)*f,0.31*(seed.y-0.51));
    var flow: vec2f = size*f*(bias+(0.27+0.47*uniforms.surge)*swell);
    var y: f32 = mix(root.y,root.w,f);
    var x: f32 = 17.31*f+TAU*seed.z+t;
    var twist: vec2f = vec2f(cos(x),sin(x))*0.151*size*smoothstep(0.0,0.093,f);
    return vec3f(root.x+flow.x+twist.x,y,root.z+flow.y+twist.y);
}
fn draw(pixel: vec2f) -> vec4f {
    var index: i32 = i32(pixel.x);
    var id: i32 = index/48;
    var f: f32 = f32(index%48);
    var span: f32 = 48.0;
    var size: f32 = 1.0;
    if (index>=1920) {
        id = 40+(index-1920)/24;
        f = f32(index%24);
        span = 24.0;
        size = 0.573;
    }
    var root: vec4f = textureLoad(rootsTex,vec2i(id,0),0);
    var seed: vec4f = textureLoad(rootsTex,vec2i(id,1),0);
    var t: f32 = phase();
    var h: f32 = f/span;
    if (span==48.0) {
        var branchId: f32 = floor(f/24.0);
        f -= 24.0*branchId;
        span = 24.0;
        h = f/span;
        seed = fract(seed+branchId*vec4f(0.33,0.211,0.63,0.71));
        root.w -= branchId*(0.41+1.151*seed.w);
    }
    var signX: f32 = f32(id%2)*2.0-1.0;
    var a: f32 = hash21(vec2i(vec2f(f32(index),317.0)));
    var b: f32 = hash21(vec2i(vec2f(f32(index),531.0)));
    var c: f32 = hash21(vec2i(vec2f(f32(index),791.0)));
    var d: f32 = hash21(vec2i(vec2f(f32(index),913.0)));
    var gl: f32 = size*(0.61+0.39*smoothstep(0.0,0.21,h));
    var flick: f32 = 0.31*sin(t+TAU*seed.z+f*0.291)+0.17*cos(2.0*t+0.731*f);
    var angle: f32 = 2.3999632*f+seed.w*13.17+1.31*a+flick;
    if (pixel.y<1.0) {
        return vec4f(socket(root,seed,h,signX,size),gl);
    }
    if (pixel.y<2.0) {
        return vec4f(socket(root,seed,min(f+1.0,span-1.0)/span,signX,size),root.z);
    }
    if (pixel.y<3.0) {
        var lengthX: f32 = (0.43+0.543*b+0.211*h+0.217*flick)*gl;
        var roll: f32 = (0.391+0.67*d)*sin(angle+t+0.27*f);
        return vec4f(cos(angle),sin(angle),lengthX,roll);
    }
    var lift: f32 = gl*(0.371+0.731*c+0.231*flick);
    var sag: f32 = gl*(0.71+0.831*b+0.17*d+0.239*flick);
    var wide: f32 = gl*(0.201+0.213*c);
    if (index>=1920) { wide *= 1.051; }
    return vec4f(lift,sag,wide,a);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
