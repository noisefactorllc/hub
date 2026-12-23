// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    cascades: f32,
    emerald: f32,
    sunbeams: f32,
    moss: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
const BAY_Z: f32 = 6.0;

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

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

var<private> moved: bool;
var<private> viewShift: f32;
fn openArc() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var moveBy: f32 = length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))*0.21;
    moveBy += length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0));
    return smoothstep(0.0001,0.211,moveBy+abs(rigFov()-1.0));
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
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    return mix(
        mix(hashCell(vec2i(i)), hashCell(vec2i(i + vec2f(1.0, 0.0))), u.x),
        mix(hashCell(vec2i(i + vec2f(0.0, 1.0))), hashCell(vec2i(i + vec2f(1.0, 1.0))), u.x),
        u.y
    );
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), u.x),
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

fn fbm4Clean(st: vec2f) -> f32 {
    var p: vec2f = st;
    var s: f32 = 0.0;
    var a: f32 = 0.5;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(p);
        p = vec2f(0.80 * p.x - 0.60 * p.y, 0.60 * p.x + 0.80 * p.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

fn gorgeCenterX(pzLin: f32) -> f32 {
    var a: f32 = pzLin * (TAU / PERIOD_Z);
    return 0.381 * sin(a) - 0.147 * cos(2.0 * a + 0.5);
}

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn springZ(id: f32) -> f32 { return 5.971+12.0*id; }
fn springY(id: f32) -> f32 { return 3.13+0.31*id; }
fn springX(id: f32) -> f32 { return -2.817+gorgeCenterX(springZ(id)); }
fn halfLight(delta: vec3f) -> vec3f { return delta*inverseSqrt(max(dot(delta,delta),0.00000001)); }
fn season() -> f32 { return fract(uniforms.time)*TAU; }
fn scroll() -> f32 { return fract(uniforms.travel)*PERIOD_Z; }
fn period(s: f32) -> f32 { return (fract(s/24.0+0.5)-0.5)*24.0; }

fn sun() -> vec3f { return normalize(vec3f(-0.191,0.489,1.0)); }
fn camera() -> vec3f {
    var t: f32 = season();
    var swayX: f32 = (sat(uniforms.drift)-0.5)*1.371+0.117*sin(t);
    return vec3f(gorgeCenterX(scroll())+swayX,1.201+0.061*cos(2.0*t),0.0);
}
fn station() -> vec3f {
    if (!moved) { return camera(); }
    return rigOrigin(camera(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
}
fn gorgeAxis(v: vec3f) -> vec3f {
    if (!moved) { return v; }
    return rigDirection(v,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0));
}
fn inFilm(v: vec3f) -> vec3f {
    if (!moved) { return v; }
    var q: vec3f = viewMatrix[0].xyz*v.x+viewMatrix[1].xyz*v.y-viewMatrix[2].xyz*v.z;
    return vec3f(q.xy,-q.z);
}

fn viewRay(coord: vec2f) -> vec3f {
    var eye: vec3f = camera();
    var uv: vec2f = (coord-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.25);
    var look: vec3f = vec3f(gorgeCenterX(scroll()+12.0)*0.73,2.31,12.0);
    var forward: vec3f = normalize(look-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),forward));
    var up: vec3f = cross(forward,right);
    if (moved) { uv *= rigFov(); }
    return gorgeAxis(normalize(forward*0.971+right*uv.x+up*uv.y));
}
fn chartSample(addr: vec2f) -> vec4f {
    var addr2: vec2f = vec2f(clamp(addr.x,0.0,1182.999),addr.y);
    var p: vec2i = vec2i(floor(addr2));
    p.y -= 576*i32(floor((f32(p.y)+0.5)/576.0));
    var nextRow: i32 = (p.y+1)%576;
    var a: vec2f = fract(addr2);
    var x0: vec4f = mix(textureLoad(landTex,p,0),textureLoad(landTex,p+vec2i(1,0),0),a.x);
    var x1: vec4f = mix(textureLoad(landTex,vec2i(p.x,nextRow),0),textureLoad(landTex,vec2i(p.x+1,nextRow),0),a.x);
    return mix(x0,x1,a.y);
}
// Project pinnate leaves from sockets on the same rock relief used
// for primary rays. Each fan bends in the current independently.
// All ferns of a reach stay in the same periodic window. Its back
// edge follows the valley heading and stays outside the visible grove.
fn groveZ(z: f32) -> f32 {
    var offset: f32 = 0.0;
    if (moved) {
        offset = station().z+9.0*(gorgeAxis(vec3f(0.0,0.0,1.0)).z-1.0);
    }
    return offset+24.0*fract((z-scroll()+3.0-offset)/24.0)-3.0;
}
fn draw(pixel: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = openArc();
    var k: i32 = i32(pixel.x);
    var row: i32 = k/6;
    var side: f32 = 2.0*f32(row%2)-1.0;
    var id: f32 = f32(row);
    var r: f32 = hashCell(vec2i(vec2f(id,37.0)));
    var z: f32 = (f32((row/2)%16)+0.11+0.77*r)*1.5;
    var height: f32 = (f32(row/32)+0.58+0.79*hashCell(vec2i(vec2f(id,71.0))))*0.941;
    var origin: f32 = 312.0+248.0*step(0.0,side);
    var x: f32 = -side*chartSample(vec2f(origin+24.0*height,z*24.0)).x;
    var base: vec3f = vec3f(x,height,groveZ(z))-station();
    var amplitude: f32 = 0.341+0.437*hashCell(vec2i(vec2f(id,55.0)))+0.319*smoothstep(2.77,4.63,height);
    var f: f32 = f32(k%6);
    var theta: f32 = 2.411*id+2.497*f;
    var swing: f32 = 0.119*sin(season()*2.0+id+f*0.41);
    var extent: f32 = amplitude*(0.61+0.861*hashCell(vec2i(vec2f(f32(k),51.0))));
    var axis: vec3f = vec3f(-side*(0.557+0.36*sin(theta)),-0.437+0.691*cos(f*4.1+id)+swing,0.79*cos(theta));
    if (height>4.37) { axis.y += 0.61; }
    if (f>4.5 && height>1.79) {
        axis = vec3f(-side*(0.24+0.13*swing),-1.0,0.181*cos(theta)+swing);
        extent *= 1.37;
    }
    // Grow a fringe from the visible rim on the upstream chart.
    // Walk down to the last solid terrace so leaves stay rooted.
    if (row>=192 && row<224) {
        var index: f32 = f32(row-192);
        x = -5.11+(index+0.37+0.53*r)*0.317;
        height = 9.37;
        for (var j: i32 = 0; j<55; j++) {
            z = -chartSample(vec2f(984.0+24.0*x,16.0+24.0*height)).x;
            if (z<17.89) { break; }
            height -= 0.079;
        }
        base = vec3f(x,height,z)-station();
        extent *= 0.691+0.317*r;
        axis = vec3f(0.93*sin(theta),0.611+0.71*cos(f*3.91+id)+swing,-0.63-0.31*r);
        if (f>4.5) { axis = vec3f(0.179*cos(theta)+swing,-1.0,-0.58); }
    }
    if (row>=224) {
        height = 5.821+0.931*(hashCell(vec2i(vec2f(id,71.0)))-0.5);
        x = -side*chartSample(vec2f(origin+24.0*height,z*24.0)).x;
        base = vec3f(x,height,groveZ(z))-station();
        extent *= 1.37;
        axis = vec3f(-side*(0.73+0.17*sin(theta)),0.371+0.79*cos(f*4.1+id)+swing,0.79*cos(theta));
        if (f>4.5) { axis.y -= 1.417; }
    }
    axis = normalize(axis)*extent;
    if (pixel.y>2.0) {
        var lengthwise: vec3f = axis/extent;
        var lateral: vec3f = normalize(cross(lengthwise,vec3f(0.37,0.97,0.13)));
        var arch: vec3f = cross(lateral,lengthwise);
        var fold: f32 = 0.73+0.631*sin(f32(k)*7.171);
        var across: vec3f = cos(fold)*lateral+sin(fold)*arch;
        return vec4f(inFilm(across),1.0/extent);
    }
    var bound: f32 = 0.319*extent;
    return vec4f(inFilm(base+axis*step(1.0,pixel.y)),bound);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
