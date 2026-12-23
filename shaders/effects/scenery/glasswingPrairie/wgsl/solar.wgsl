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
    gust: f32,
    furl: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var sieveTex: texture_2d<f32>;

@group(0) @binding(3) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(4) var<uniform> viewTanHalfFov: f32;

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

var<private> moved: bool;
var<private> viewShift: f32;
fn leaving() -> f32 {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3f(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3f(0.0,0.0,5.0))+abs(rigFov()-1.0));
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

const TAU: f32 = 6.28318530718;
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn sun() -> vec3f { return normalize(vec3f(0.136,0.135,1.0)); }
// Asymmetric costal margin and scalloped trailing edge. The same
// membrane and contour are used for the camera and solar visibility.
fn wingSD(st: vec2f, seed: f32) -> f32 {
    var u: f32 = sat(0.5+0.5*st.y);
    var envelope: f32 = pow(sat(4.0*u*(1.0-u)),0.633)*(0.594+0.421*u);
    var scallop: f32 = 0.046*sin(u*23.0+TAU*seed)*smoothstep(0.24,0.85,u);
    var arch: f32 = mix(0.821+scallop,0.957+0.04*cos(seed*19.0),smoothstep(-0.23,0.18,st.x));
    var shift: f32 = 0.094*sin(TAU*0.5*u)-0.039*sin(TAU*u);
    return max(abs(st.x-shift)-envelope*arch,abs(st.y)-1.0);
}

fn membrane(eye: vec3f, ray: vec3f, center: vec3f, across: vec4f, axis: vec4f, up: vec4f, seed: f32) -> vec3f {
    var mid: f32 = dot(center-eye,ray);
    var offset: vec3f = eye-center+mid*ray;
    var uv: vec2f = vec2f(dot(offset,across.xyz)/across.w,dot(offset,axis.xyz)/axis.w);
    var dv: vec2f = vec2f(dot(ray,across.xyz)/across.w,dot(ray,axis.xyz)/axis.w);
    var camber: f32 = up.w;
    var curl: f32 = 0.32*camber;
    var a: f32 = camber*sq(dv.y)+curl*sq(dv.x);
    var b: f32 = dot(ray,up.xyz)+2.0*(camber*uv.y*dv.y+curl*uv.x*dv.x);
    var c: f32 = dot(offset,up.xyz)+camber*(sq(uv.y)-1.0)+curl*sq(uv.x);
    var det: f32 = b*b-4.0*a*c;
    if (det <= 0.0) { return vec3f(180.0,0.0,0.0); }
    var q: f32 = -0.5*(b+(2.0*step(0.0,b)-1.0)*sqrt(det));
    var r0: f32 = c/q;
    var r1: f32 = q/max(0.0000000001,a);
    for (var j: i32 = 0; j < 2; j++) {
        var k: f32 = min(r0,r1);
        if (j > 0) { k = max(r0,r1); }
        var st: vec2f = uv+k*dv;
        if (mid+k > 0.0 && abs(st.x) <= 1.0 && abs(st.y) < 1.0 && wingSD(st,seed) <= 0.0) {
            return vec3f(mid+k,st);
        }
    }
    return vec3f(180.0,0.0,0.0);
}
// The closest approach to each section gives the radius and normal
// of a tapering stalk. Overlapping spherical ends keep the joints closed.
fn stalk(eye: vec3f, ray: vec3f, foot: vec3f, bow: vec4f, tip: vec4f) -> vec3f {
    var best: vec3f = vec3f(180.0);
    var last: vec3f = foot;
    for (var j: i32 = 1; j <= 6; j++) {
        var v: f32 = f32(j)/6.0;
        var end: vec3f = mix(mix(foot,bow.xyz,v),mix(bow.xyz,tip.xyz,v),v);
        var d: vec3f = end-last;
        var p: vec3f = last-eye;
        var a: vec3f = p-ray*dot(p,ray);
        var b: vec3f = d-ray*dot(ray,d);
        var t: f32 = sat(-dot(a,b)/max(0.000000001,dot(b,b)));
        var u: f32 = v-(1.0-t)/6.0;
        var radius: f32 = mix(bow.w,tip.w,u);
        var o: vec3f = a+t*b;
        var f: f32 = sq(radius)-dot(o,o);
        if (f >= 0.0) {
            var dist: f32 = dot(p+d*t,ray)-sqrt(f);
            if (dist > 0.0 && dist < best.x) { best = vec3f(dist,u,sqrt(f)/radius); }
        }
        last = end;
    }
    return best;
}

fn bud(eye: vec3f, ray: vec3f, origin: vec3f, u: vec4f, v: vec4f, w: vec4f) -> f32 {
    var rel: vec3f = eye-origin;
    var size: vec3f = vec3f(u.w,v.w,w.w);
    var a: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel))/size;
    var b: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray))/size;
    var scale: f32 = 1.0/dot(b,b);
    var mid: f32 = -dot(a,b)*scale;
    var foot: vec3f = a+b*mid;
    var r2: f32 = 1.0-dot(foot,foot);
    if (r2 <= 0.0) { return 180.0; }
    return mid-sqrt(r2*scale);
}
// Keep the opaque surface and both front membranes separately.

fn trace(eye: vec3f, ray: vec3f, limit: f32, bin: vec2f, layer: i32) -> vec4f {
    var best: vec3f = vec3f(limit);
    var ids: vec3f = vec3f(0.0);
    var cell: vec2i = clamp(vec2i(bin*512.0),vec2i(0),vec2i(511));
    var groups: i32 = 3;
    if (viewShift>0.0) { groups = 12; }
    for (var groupId: i32 = 0; groupId < groups; groupId++) {
        var sector: i32 = groupId/3;
        var y: i32 = layer*6+groupId%3+sector*12;
        var wide: vec4f = textureLoad(sieveTex,vec2i(cell.x,y),0);
        var high: vec4f = textureLoad(sieveTex,vec2i(cell.y,y+3),0);
        for (var ch: i32 = 0; ch < 4; ch++) {
            var bits: u32 = u32(wide[ch]) & u32(high[ch]);
            for (var k: i32 = 0; k < 24; k++) {
                if (bits == 0u) { break; }
                var next: u32 = bits & (bits-1u);
                var index: i32 = i32(bitcast<u32>(f32(next ^ bits)) >> 23u)-127;
                var i: i32 = sector*252+groupId%3*96+ch*24+index;
                bits = next;
                var p: vec4f = textureLoad(poseTex,vec2i(0,i),0);
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var key: f32 = f32(i+1);
                if (p.w < 1.0) {
                    var d: f32 = membrane(eye,ray,p.xyz,u,v,w,p.w).x;
                    if (d >= best.x || d >= best.z) { continue; }
                    if (d < best.y) {
                        best.z = best.y;
                        ids.z = ids.y;
                        best.y = d;
                        ids.y = key;
                    } else {
                        best.z = d;
                        ids.z = key;
                    }
                } else {
                    var d: f32 = 180.0;
                    if (p.w > 1.9) { d = stalk(eye,ray,p.xyz,u,v).x; }
                    else { d = bud(eye,ray,p.xyz,u,v,w); }
                    if (d > 0.0 && d < best.x) {
                        best.x = d;
                        ids.x = key;
                    }
                }
            }
        }
    }
    return vec4f(best,0.0);
}
fn draw(pixel: vec2f) -> vec4f {
    moved = rigChanged();
    viewShift = leaving();
    var start: vec3f = vec3f((pixel-vec2f(256.0,139.0))*0.03125,0.0)+sun()*(19.0/sun().z);
    var hit: vec4f = trace(start,-sun(),38.0,pixel/vec2f(512.0,256.0),1);
    return vec4f(vec3f(19.0)-hit.xyz*sun().z,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
