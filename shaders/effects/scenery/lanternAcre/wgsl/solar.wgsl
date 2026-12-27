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
    draft: f32,
    flame: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;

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
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

// Open at the base. Join two ellipsoidal shells of different height
// along their common equator. Both roots matter through the aperture.
fn envelope(p: vec3f, v: vec3f, limit: f32) -> f32 {
    var nearT: f32 = limit;
    for (var j: i32 = 0; j < 2; j++) {
        var scale: f32 = 0.59;
        if (j==1) { scale = 1.66666667; }
        var a: vec3f = vec3f(p.x,(p.y-0.4)*scale,p.z);
        var d: vec3f = vec3f(v.x,v.y*scale,v.z);
        var k: f32 = 1.0/dot(d,d);
        var m: f32 = -dot(a,d)*k;
        var foot: vec3f = a+m*d;
        var h: f32 = (1.0-dot(foot,foot))*k;
        if (h<=0.0) { continue; }
        var halfT: f32 = sqrt(h);
        var first: f32 = m-halfT;
        var last: f32 = m+halfT;
        var y0: f32 = p.y+v.y*first;
        var y1: f32 = p.y+v.y*last;
        if (first>0.0 && y0>=-1.0 && ((j==0 && y0<=0.4) || (j==1 && y0>=0.4))) { nearT = min(first,nearT); }
        if (last>0.0 && y1>=-1.0 && ((j==0 && y1<=0.4) || (j==1 && y1>=0.4))) { nearT = min(last,nearT); }
    }
    return nearT;
}

fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = vec3f(flank(ray.x),flank(ray.y),flank(ray.z))/max(abs(ray),vec3f(0.0000001));
    var rayInv: f32 = 1.0/dot(ray,ray);
    for (var g: i32 = 0; g < 25; g++) {
        var lo: vec4f = textureLoad(boundsTex,vec2i(0,g),0);
        var hi: vec4f = textureLoad(boundsTex,vec2i(1,g),0);
        var t0g: vec3f = (lo.xyz-eye)*inv;
        var t1g: vec3f = (hi.xyz-eye)*inv;
        var entry: vec3f = min(t0g,t1g);
        var exitT: vec3f = max(t0g,t1g);
        var start: f32 = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (var i: i32 = i32(lo.w); i < i32(hi.w); i++) {
            var rel: vec3f = eye-textureLoad(poseTex,vec2i(0,i),0).xyz;
            var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
            var foot: vec3f = rel-dot(ray,rel)*rayInv*ray;
            if (dot(foot,foot)>sq(u.w*1.411)) { continue; }
            var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
            var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
            var size: vec3f = vec3f(u.w,v.w,w.w);
            var a: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel))/size;
            var b: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray))/size;
            var hit: f32 = envelope(a,b,best.x);
            if (hit<best.x) { best = vec3f(hit,f32(i),0.0); }
            if (abs(b.y)>0.00001) {
                var span: f32 = (-1.0-a.y)/b.y;
                var r: f32 = length(a.xz+span*b.xz);
                if (span>0.0 && span<best.x && r<0.574 && r>0.528) {
                    best = vec3f(span,f32(i),1.0);
                }
            }
            var p: vec3f = (a+vec3f(0.0,0.867,0.0))*vec3f(11.91,4.37,11.91);
            var d: vec3f = b*vec3f(11.91,4.37,11.91);
            var invD: f32 = 1.0/dot(d,d);
            var z: f32 = -dot(p,d)*invD;
            var q: vec3f = p+z*d;
            var h: f32 = 1.0-dot(q,q);
            if (h>0.0) {
                var flameT: f32 = z-sqrt(h*invD);
                if (flameT>0.0 && flameT<best.x) { best = vec3f(flameT,f32(i),2.0); }
            }
        }
    }
    return best;
}
fn sun() -> vec3f { return normalize(vec3f(-0.14,0.07,1.0)); }

// Parallel solar rays through an orthographic slice shared by surfaces and mist.
fn draw(pixel: vec2f) -> vec4f {
    var axis: vec3f = sun()/sun().z;
    var start: vec3f = vec3f((pixel-vec2f(256.0,128.0))*0.077,0.0)+axis*142.0;
    var hit: vec3f = trace(start,-axis,150.0);
    return vec4f(142.0-hit.x,hit.z,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
