// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    lavender: f32,
    sunlight: f32,
    breeze: f32,
    haze: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var crestTex: texture_2d<f32>;
@group(0) @binding(2) var patchTex: texture_2d<f32>;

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

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }
fn tile(p: vec2f, count: vec2f) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-count*floor(l/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn ribbon(z: f32) -> f32 {
    var a: f32 = cp(z);
    return 1.301*sin(a-0.719)+0.173*sin(2.0*a+0.811);
}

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

fn rail() -> vec3f {
    var t: f32 = wave();
    var z: f32 = fract(uniforms.travel)*24.0;
    var x: f32 = ribbon(z)+0.473+2.791*(uniforms.drift-0.5)+0.161*sin(2.0*t);
    var y: f32 = 1.577+0.976*(uniforms.altitude-0.48)+0.119*cos(cp(z)*2.0)+0.073*sin(t);
    return vec3f(x,y,z);
}

// The authored pitch and sway stay in the ray. Build the orbit frame
// from heading alone so a turn about world up keeps the horizon level.
fn shotAxis(a: vec3f) -> vec3f {
    var t: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.62,1.51,uniforms.resolution.x/uniforms.resolution.y);
    let xz = turn(a.xz,-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(uniforms.drift-0.5));
    return vec3f(xz.x,a.y,xz.y);
}

fn camera() -> vec3f {
    let eye: vec3f = rail();
    if (!rigChanged()) { return eye; }
    return rigOrigin(eye, shotAxis(vec3f(1.0,0.0,0.0)), shotAxis(vec3f(0.0,1.0,0.0)), shotAxis(vec3f(0.0,0.0,1.0)), 3.2);
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.62,1.51,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.21*uniforms.resolution.x);
    if (rigChanged()) { p *= rigFov(); }
    p = turn(p,0.0057*sin(t*2.0));
    var yz: vec2f = turn(vec2f(p.y,1.046-0.179*tall),0.071+0.071*(uniforms.altitude-0.48)+0.011*sin(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),-0.126-0.151*tall+0.036*sin(t+0.691)+0.113*(uniforms.drift-0.5));
    let ray: vec3f = normalize(vec3f(xz.x,yz.x,xz.y));
    if (!rigChanged()) { return ray; }
    return rigDirection(ray, shotAxis(vec3f(1.0,0.0,0.0)), shotAxis(vec3f(0.0,1.0,0.0)), shotAxis(vec3f(0.0,0.0,1.0)));
}

fn mas() -> vec3f {
    var a: f32 = cp(rail().z);
    return vec3f(6.37,1.285,15.81-1.413*sin(a));
}
// Slide both maps in whole columns, keeping every root and seed
// in world coordinates, including when travelling past the field.
fn columnOffset() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var x: f32 = camera().x;
    return floor((x-clamp(x,-1.25,1.25))*32.0);
}
fn anchor() -> f32 {
    // The cache follows the view. Its origin moves by whole plant rows.
    var row: f32 = floor(camera().z*32.0);
    if (!rigChanged()) { return row; }
    var z: f32 = viewRay(vec2f(0.5)).z;
    var share: f32 = sat(0.5-0.671*z/max(1.0,rigFov()));
    return row-2.0*floor(383.0*share);
}
// Solve for the nearest crossing on each bilinear patch, including
// the double root along the skyline of an arch.
fn patchTrace(eye: vec3f, ray: vec3f, span: f32) -> f32 {
    var size: f32 = 32.0;
    var offset: vec2f = vec2f(575.5-columnOffset(),-0.5-anchor());
    var q: vec2f = eye.xz*size+offset;
    var v: vec2f = ray.xz*size;
    var cell: vec2f = floor(q);
    var positive: vec2f = step(vec2f(0.0),v);
    var side: vec2f = positive*2.0-vec2f(1.0);
    var stride: vec2f = vec2f(1.0)/max(abs(v),vec2f(0.000001));
    var edges: vec2f = abs(positive-fract(q))*stride;
    var entry: f32 = 0.0;
    for (var k: i32 = 0; k<20; k++) {
        // Offsets span the entire bounded ray interval in both maps.
        var ix: i32 = i32(cell.x);
        var iz: i32 = i32(cell.y);
        var lo: vec2i = clamp(vec2i(ix,iz),vec2i(0),vec2i(1151,767));
        var corners: vec4f = textureLoad(patchTex,lo,0);
        if (ix<0) { corners = corners.xxzz; }
        var endT: f32 = min(min(edges.x,edges.y),span);
        var lengthT: f32 = max(0.0,endT-entry);
        var a: vec2f = q-cell+entry*v;
        var b: vec2f = v*lengthT;
        var xy: f32 = corners.x+corners.w-corners.y-corners.z;
        var grad: vec2f = corners.yz-vec2f(corners.x);
        var c: f32 = eye.y+ray.y*entry-(corners.x+dot(grad,a)+xy*a.x*a.y);
        if (c<=0.0) { return entry; }
        var slope: f32 = dot(grad+xy*a.yx,b)-ray.y*lengthT;
        var curve: f32 = -xy*b.x*b.y;
        var disc: f32 = slope*slope-4.0*c*curve;
        if (disc>=0.0) {
            var den: f32 = slope+sqrt(disc);
            if (den>=2.0*c) { return entry+lengthT*(2.0*c/den); }
        }
        if (endT>=span) { break; }
        if (edges.x<edges.y) {
            cell.x += side.x;
            edges.x += stride.x;
        } else {
            cell.y += side.y;
            edges.y += stride.y;
        }
        entry = endT;
    }
    return 211.0;
}

fn ceilingAt(p: vec2f) -> vec4f {
    var q: vec2f = vec2f(p.x*32.0+576.0-columnOffset(),p.y*32.0-anchor());
    return textureLoad(crestTex,clamp(vec2i(q/6.0),vec2i(0),vec2i(191,127)),0);
}

fn groundDepth(eye: vec3f, ray: vec3f) -> f32 {
    if (eye.y>1.28 && ray.y>0.171) { return 211.0; }
    var last: f32 = min(34.0,23.81/max(0.051,ray.z));
    var offsetZ: f32 = (floor(eye.z*32.0)-anchor())/32.0;
    if (offsetZ>0.0) {
        var reach: f32 = mix(offsetZ,23.81-offsetZ,step(0.0,ray.z));
        last = min(last,max(0.0,reach)/max(0.0001,abs(ray.z)));
    }
    var start: f32 = max(0.15,(eye.y-2.293)/max(0.0001,-ray.y));
    for (var stepId: i32 = 0; stepId<24; stepId++) {
        var d: f32 = start+f32(stepId)*1.46;
        if (d>last) { break; }
        var coarse: vec4f = ceilingAt(eye.xz+ray.xz*(d+0.73));
        if (eye.y+ray.y*d+min(0.0,ray.y*1.46)>coarse.x+0.0001) { continue; }
        for (var row: i32 = 0; row<4; row++) {
            var a: f32 = d+f32(row)*0.365;
            if (a>=last) { break; }
            var peak: vec4f = ceilingAt(eye.xz+ray.xz*(a+0.1825));
            var p: vec3f = eye+ray*a;
            if (p.y+min(0.0,ray.y*0.365)>peak.z+0.0001) { continue; }
            var hit: f32 = patchTrace(p,ray,min(last-a,0.365));
            if (hit<1.0) { return a+hit; }
        }
    }
    return 211.0;
}

fn draw(uv: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var ray: vec3f = viewRay(uv);
    var terrain: f32 = groundDepth(eye,ray);
    return vec4f(terrain,0.0,0.0,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
