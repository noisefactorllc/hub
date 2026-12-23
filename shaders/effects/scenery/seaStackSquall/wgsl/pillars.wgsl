// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    swell: f32,
    squall: f32,
    horizonBreak: f32,
    spray: f32,
    basalt: f32,
    drift: f32,
    exposure: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 36.0;

fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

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

fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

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

fn fbm3Z(p: vec2f, repY: f32) -> f32 {
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    var q: vec2f = p;
    var r: f32 = repY;
    for (var i: i32 = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2f(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn centerX(z: f32) -> f32 {
    var a: f32 = z*(TAU/36.0);
    return 0.57*sin(a)-0.23*cos(2.0*a+0.5);
}

// Top, spring of the opening, face scale and a stable fracture key.
fn draw(pixel: vec2f) -> vec4f {
    var cell: vec2f = floor(pixel);
    var key: f32 = hash21(vec2i(cell));
    var x: f32 = (cell.x-36.0+fract(cell.y*0.5))*0.433012702;
    var z: f32 = cell.y*0.375;
    var dx: f32 = x-centerX(z);
    var side: f32 = 2.0*step(0.0,dx)-1.0;
    var u: f32 = abs(dx);
    var a: f32 = z*TAU/36.0;
    var slope: f32 = sin(a+side*1.27);
    var crushed: f32 = fbm3Z(vec2f(x*0.591,z*(20.0/36.0)),20.0);
    var massif: f32 = 10.1+1.13*slope+4.31*bell((z-22.0)*0.213)+0.73*cos(a*2.0-0.71*side);
    var fjord: f32 = massif+3.537*(crushed-0.5);
    var rise: f32 = smoothstep(-0.83,0.71,u-fjord);
    var crown: f32 = 8.39+2.41*cos(2.0*a+side*1.47)+0.97*sin(a+0.81*x);
    var top: f32 = mix(-2.31,crown,rise);
    var terrace: f32 = (u-fjord+2.37)*0.56+1.91*(crushed-0.37);
    top = max(top,terrace);
    top = max(top,2.11-1.61*length(vec2f(u-7.11,(z-6.91-side)*0.79)));
    var cutZ: f32 = 13.11+side*1.37;
    var offset: f32 = z-cutZ;
    var opening: f32 = 7.21+side*0.57;
    var joint: f32 = u-opening;
    var foot: f32 = opening-2.11;
    var arch: f32 = -3.0;
    if (abs(offset)<0.81+0.87*crushed && u>foot-0.71 && u<massif+1.73) {
        var toe: f32 = u-foot;
        var spine: f32 = 0.973*bell(1.731*toe)+0.91*bell(2.11*(toe-0.33));
        var height: f32 = 4.19+spine-0.731*abs(offset)-1.89*max(0.0,-toe)+0.37*side;
        height += 0.69*max(0.0,joint);
        var mouth: f32 = 1.0-sq((joint-0.563*offset)/1.33);
        if (mouth>0.0) { arch = 0.41+1.97*sqrt(mouth)+0.51*(key-0.53); }
        top = max(top,height);
    }
    var back: f32 = length(vec2f(u-6.19-0.47*side,(z-19.11-2.19*side)*0.63));
    top = max(top,4.911+0.231*side-2.19*back);
    top += (0.59+1.11*uniforms.basalt)*(1.87*(crushed-0.49)+0.79*(key-0.5))*smoothstep(-1.71,3.91,top);
    var retreat: f32 = smoothstep(11.91,14.11,abs(x));
    top = mix(top,-3.0,retreat);
    if (rigChanged()) {
        // A low reef along the outer shore, hidden from the original shot.
        var line: f32 = 13.3+1.7*(noise2Z(vec2f(x*0.13+5.0*side,z*(9.0/36.0)),9.0)-0.5);
        var reef: f32 = 2.61*noise2Z(vec2f(x*0.83,z*(31.0/36.0)),31.0)-0.93+0.71*(key-0.5)-1.13*abs(abs(x)-line);
        if (abs(x)>11.9) { top = mix(top,max(top,reef),leaving()); }
    }
    if (u<2.73) { top = -2.9; }
    return vec4f(top,arch,0.159+0.043*key,key);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
