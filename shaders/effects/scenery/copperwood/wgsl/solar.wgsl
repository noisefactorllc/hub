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
    spread: f32,
    twist: f32,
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



fn sun() -> vec3f { return normalize(vec3f(0.61,0.578,1.0)); }
// A split outer lip and a narrow petiole share one curved sheet.
fn lip(ang: f32, key: f32) -> f32 {
    var scallop: f32 = 0.051*sin(ang*13.0+key*6.2831853)+0.031*cos(ang*25.0);
    return 1.72+scallop-0.27*exp(-ang*ang*36.0);
}
fn bladeAt(p: vec2f, key: f32) -> bool {
    if (p.y<0.0 || p.y>1.81 || abs(p.x)>1.55) { return false; }
    if (abs(p.x)<0.027 && p.y<0.45) { return true; }
    if (key>=2.0) {
        var width: f32 = 0.35*sin(max(0.0,p.y-0.11)*1.86);
        return abs(p.x-0.13*sin(p.y*2.27))<width;
    }
    var curve: f32 = 1.71*(p.y-0.21)+0.17*sin((p.y-0.21)*4.51);
    if (abs(p.x)>curve || abs(p.x)>1.41-0.92*(p.y-0.87)*(p.y-0.87)) { return false; }
    var ang: f32 = atan2(p.x,max(p.y,0.0001));
    var r: f32 = dot(p,p);
    if (r<1.66) { return true; }
    var edge: f32 = lip(ang,key);
    return r<=edge*edge;
}
fn fan(orig: vec3f, d: vec3f, key: f32) -> f32 {
    var o: vec3f = orig+vec3f(0.0,1.0,0.0);
    var a: f32 = 0.19*d.x*d.x-0.17*d.y*d.y;
    var b: f32 = 0.38*d.x*o.x+(0.19-0.34*o.y)*d.y-d.z;
    var c: f32 = 0.19*o.x*o.x+o.y*(0.19-0.17*o.y)-o.z;
    var disc: f32 = b*b-4.0*a*c;
    if (disc<=0.0) { return 10000.0; }
    var q: f32 = -0.5*(b+mix(-1.0,1.0,step(0.0,b))*sqrt(disc));
    var t0: f32 = q/max(1e-9,abs(a))*sign(a);
    var t1: f32 = c/q;
    var best: f32 = 10000.0;
    if (abs(a)>1e-9 && abs(t0)<2.1 && bladeAt(o.xy+t0*d.xy,key)) { best=t0; }
    if (t1<best && abs(t1)<2.1 && bladeAt(o.xy+t1*d.xy,key)) { best=t1; }
    return best;
}
// Envelope of a ball whose radius varies continuously along the axis.
fn capAt(o: vec3f, d: vec3f, r: f32) -> f32 {
    var along: f32 = dot(o,d);
    var perp: vec3f = o-d*along;
    var disc: f32 = r*r-dot(perp,perp);
    if (disc<0.0) { return 1000.0; }
    return -along-sqrt(disc);
}
fn timber(o: vec3f, d: vec3f, ra: f32, rb: f32, h: f32) -> f32 {
    var k: f32 = (rb-ra)/(2.0*h);
    var r: f32 = 0.5*(ra+rb);
    var m: f32 = 1.0-k*k;
    var a: f32 = m-d.y*d.y;
    var b: f32 = m*dot(o.xz,d.xz)-(r+k*o.y)*k*d.y;
    var c: f32 = m*dot(o.xz,o.xz)-(r+k*o.y)*(r+k*o.y);
    var disc: f32 = b*b-a*c;
    if (disc>=0.0 && abs(a)>1e-8) {
        var t: f32 = (-b-sqrt(disc))/a;
        if (abs(o.y+t*d.y+k*r)<m*h) { return t; }
    }
    return min(capAt(o+vec3f(0.0,h,0.0),d,ra),capAt(o-vec3f(0.0,h,0.0),d,rb));
}
fn trace(eye: vec3f, ray: vec3f, limit: f32, groups: i32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = vec3f(1.0)/(ray+vec3f(1e-8));
    for (var g: i32 = 0; g < groups; g++) {
        var lo: vec4f = textureLoad(boundsTex,vec2i(0,g),0);
        var hi: vec4f = textureLoad(boundsTex,vec2i(1,g),0);
        var t0g: vec3f = (lo.xyz-eye)*inv;
        var t1g: vec3f = (hi.xyz-eye)*inv;
        var entry: vec3f = min(t0g,t1g);
        var exitT: vec3f = max(t0g,t1g);
        var start: f32 = max(0.0,max(entry.x,max(entry.y,entry.z)));
        if (start >= best.x || start > min(exitT.x,min(exitT.y,exitT.z))) { continue; }
        for (var i: i32 = i32(lo.w); i < i32(hi.w); i++) {
            var center: vec4f = textureLoad(poseTex,vec2i(0,i),0);
            var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
            var off: vec3f = eye-center.xyz;
            var proj: f32 = -dot(off,ray);
            var rel: vec3f = off+proj*ray;
            var r0: f32 = 2.05*v.w;
            if (center.w<1.0) { r0=v.w+textureLoad(poseTex,vec2i(1,i),0).w; }
            if (dot(rel,rel)>r0*r0 || proj-r0>=best.x) { continue; }
            var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
            var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
            var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            var hit: f32 = proj;
            if (center.w>=1.0) {
                hit += u.w*fan(o/u.w,d,center.w);
            } else {
                hit += timber(o,d,u.w,w.w,v.w);
            }
            if (hit>0.0 && hit<best.x) { best=vec3f(hit,f32(i),0.0); }
        }
    }
    return best;
}
fn canopy(p: vec2f) -> f32 {
    var branch: vec2f = vec2f(p.x-0.7*p.y,0.47*p.y);
    var cloud: f32 = fbm(branch*1.13+vec2f(0.07*sin(6.2831853*fract(uniforms.time)),0.0));
    return smoothstep(0.44,0.59,cloud);
}
// Closest blocker in sunlight space. Use the same intersections as the camera.
fn draw(pixel: vec2f) -> vec4f {
    var axis: vec3f = sun();
    var lightOrigin: vec3f = vec3f((pixel-vec2f(355.0,172.0))*0.069,0.0)+axis*(47.0/axis.z);
    var hit: vec3f = trace(lightOrigin,-axis,65.0/axis.z,60);
    var shade: f32 = canopy(lightOrigin.xy);
    var clearing: vec3f = vec3f((pixel-vec2f(256.0,133.0))*0.181,0.0)+axis*(47.0/axis.z);
    var grove: vec3f = trace(clearing,-axis,91.0/axis.z,136);
    var blocker: f32 = 47.0-grove.x*axis.z;
    if (grove.y<0.0) { blocker = -181.0; }
    return vec4f(47.0-hit.x*axis.z,shade,blocker,canopy(clearing.xy));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
