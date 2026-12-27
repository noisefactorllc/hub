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
    incline: f32,
    lift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var binsTex: texture_2d<f32>;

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

fn turnTime() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(a: f32) -> f32 { return exp(-a*a); }
fn sideOf(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }
fn reciprocal(x: f32) -> f32 { return sideOf(x)/max(0.00000001,abs(x)); }
fn inverseRay(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.00000001));
}
fn camera() -> vec3f {
    return vec3f(2.717*(uniforms.travel-0.5),2.719+0.93*(uniforms.altitude-0.5),2.19*(uniforms.approach-0.5));
}
fn sun() -> vec3f { return vec3f(-0.213,1.0,0.171); }
fn projectSun(p: vec3f) -> vec2f {
    return (p.xz-p.y*sun().xz-vec2f(0.0,14.31))/12.0;
}
// The tilt frame carries the tooth roots, heated rims, suspension
// and discharge nozzles. Only the rim and teeth turn in this frame.
fn wheelR(k: f32) -> f32 { return 1.817+1.907*k; }
fn wheelA(k: f32) -> f32 {
    return (uniforms.incline-0.51)*(0.173-0.049*k)*cos(2.91*k)+0.023*sin(turnTime()+k*2.1);
}
fn spin(k: f32) -> f32 {
    var t: f32 = turnTime();
    return t*(1.0-4.0*fract(0.5*k))+0.079*sin(3.0*t+k)+0.191*k;
}
fn gauge(k: f32) -> f32 { return 0.193+0.061*k; }
fn wheel(k: f32) -> vec3f {
    return vec3f(0.0,5.371+1.373*k+0.719*(uniforms.lift-0.5),14.31);
}
fn axial(k: f32) -> vec3f {
    var a: f32 = wheelA(k);
    return vec3f(0.0,cos(a),sin(a));
}
fn radiusAxis(k: f32, theta: f32) -> vec3f {
    var a: f32 = wheelA(k);
    return vec3f(cos(theta),-sin(theta)*sin(a),sin(theta)*cos(a));
}
// A shared set of masks projects exact oriented components into
// perspective tiles and the overhead transmission atlas.
fn trace(eye: vec3f, ray: vec3f, limit: f32, tileUV: vec2f, viewId: i32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var tile: vec2i = clamp(vec2i((tileUV+vec2f(1.0))*vec2f(32.0,24.0)),vec2i(0),vec2i(63,47));
    for (var g: i32 = 0; g<14; g++) {
        var words: vec4f = textureLoad(binsTex,tile+vec2i(64*g,48*viewId),0);
        if (dot(words,vec4f(1.0))==0.0) { continue; }
        for (var lane: i32 = 0; lane<4; lane++) {
            var bits: u32 = u32(words[lane]);
            for (var j: i32 = 0; j<20; j++) {
                if (bits==0u) { break; }
                var i: i32 = 80*g+20*lane+i32(bitcast<u32>(f32(bits & (~bits+1u)))>>23u)-127;
                bits = bits & (bits-1u);
                var origin: vec4f = textureLoad(poseTex,vec2i(0,i),0);
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var rel: vec3f = eye-origin.xyz;
                var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
                var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
                var extent: vec3f = vec3f(u.w,v.w,w.w);
                var inv: vec3f = inverseRay(d);
                var c0: vec3f = (-extent-o)*inv;
                var c1: vec3f = (extent-o)*inv;
                var lo: vec3f = min(c0,c1);
                var hi: vec3f = max(c0,c1);
                var nearT: f32 = max(lo.x,max(lo.y,lo.z));
                var farT: f32 = min(hi.x,min(hi.y,hi.z));
                if (nearT>=min(best.x,farT) || farT<0.0) { continue; }
                if (origin.w>=20.0) {
                    var a: f32 = dot(d.xz,d.xz);
                    if (a>0.000000001) {
                        var middle: f32 = -dot(o.xz,d.xz)/a;
                        var r: vec2f = o.xz+d.xz*middle;
                        var h: f32 = sq(extent.x)-dot(r,r);
                        if (h<=0.0) { continue; }
                        var span: f32 = sqrt(h/a);
                        nearT = max(nearT,middle-span);
                        farT = min(farT,middle+span);
                    } else if (dot(o.xz,o.xz)>sq(extent.x)) { continue; }
                }
                if (nearT>0.0 && nearT<min(best.x,farT)) {
                    best = vec3f(nearT,f32(i),farT-nearT);
                }
            }
        }
    }
    return best;
}
// Intersect an annular cylinder, retaining both intervals across the bore.
fn sleeve(o: vec3f, d: vec3f, ring: f32, bore: f32, h: f32) -> f32 {
    var slab: vec2f = (vec2f(-h,h)-vec2f(o.y))*reciprocal(d.y);
    var lo: f32 = min(slab.x,slab.y);
    var hi: f32 = max(slab.x,slab.y);
    var a: f32 = dot(d.xz,d.xz);
    if (a<0.000000001) {
        var r: f32 = length(o.xz);
        if (r<ring && r>=bore && lo>0.0) { return lo; }
        return 131.0;
    }
    var mid: f32 = -dot(d.xz,o.xz)/a;
    var c: vec2f = o.xz+d.xz*mid;
    var dist: f32 = dot(c,c);
    var disc: f32 = ring*ring-dist;
    if (disc<=0.0) { return 131.0; }
    var delta: f32 = sqrt(disc/a);
    lo = max(lo,mid-delta);
    hi = min(hi,mid+delta);
    var inside: f32 = bore*bore-dist;
    if (inside>0.0) {
        var core: f32 = sqrt(inside/a);
        if (lo>=mid-core && lo<mid+core) { lo = mid+core; }
    }
    if (lo<hi && lo>0.0) { return lo; }
    return 131.0;
}
fn machine(eye: vec3f, ray: vec3f, raw: vec3f) -> vec3f {
    var hit: vec3f = raw;
    for (var i: i32 = 0; i<3; i++) {
        var k: f32 = f32(i);
        var rel: vec3f = eye-wheel(k);
        var a: f32 = -wheelA(k);
        var o: vec3f = vec3f(rel.x,turn(rel.yz,a));
        var d: vec3f = vec3f(ray.x,turn(ray.yz,a));
        var r: f32 = wheelR(k);
        var distanceT: f32 = sleeve(o,d,r+0.017,r-0.311-0.081*k,gauge(k));
        if (distanceT<hit.x) { hit = vec3f(distanceT,1120.0+k,0.0); }
    }
    var local: vec3f = eye-vec3f(0.0,1.011,14.31);
    var apron: f32 = sleeve(local,ray,3.931,3.679,1.107);
    if (apron<hit.x) { hit = vec3f(apron,1123.0,0.0); }
    var lip: f32 = sleeve(local-vec3f(0.0,0.991,0.0),ray,4.047,3.661,0.11);
    if (lip<hit.x) { hit = vec3f(lip,1124.0,0.0); }
    var steel: f32 = sleeve(local-vec3f(0.0,1.059,0.0),ray,3.701,0.0,0.037);
    if (steel<hit.x) { hit = vec3f(steel,1125.0,0.0); }
    return hit;
}
fn draw(pixel: vec2f) -> vec4f {
    var coord: vec2f = pixel/vec2f(192.0)-vec2f(1.0);
    var base: vec3f = vec3f(coord.x*12.0,0.0,14.31+coord.y*12.0);
    var eye: vec3f = base+sun()*19.0;
    var ray: vec3f = -sun();
    var hit: vec3f = trace(eye,ray,22.0,coord,1);
    hit = machine(eye,ray,hit);
    return vec4f(19.0-hit.x,hit.z,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
