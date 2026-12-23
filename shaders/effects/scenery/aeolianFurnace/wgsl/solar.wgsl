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
    pitch: f32,
    heat: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;

fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn sun() -> vec3f { return normalize(vec3f(0.56,0.085,1.0)); }

// Signed transverse coordinate along a swept vane, normalized by its chord.
fn chord(p: vec2f, phase: f32) -> f32 {
    var r: f32 = length(p);
    var v: vec2f = p/max(0.0001,r);
    var a: vec2f = vec2f(v.x*v.x-v.y*v.y,2.0*v.x*v.y);
    var lobes: vec2f = vec2f(a.x*a.x-a.y*a.y,2.0*a.x*a.y);
    var curve: vec2f = turn(lobes,-4.0*(phase+0.52*r-0.12));
    var width: f32 = (0.15+0.079*uniforms.pitch)*(0.19+sin(3.14159*r))*smoothstep(0.0,0.19,1.0-r);
    return (1.0-curve.x)*sq(r)/max(0.000001,sq(width));

}

fn trace(eye: vec3f, ray: vec3f, limit: f32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var inv: vec3f = vec3f(1.0)/(ray+vec3f(1e-8));
    for (var g: i32 = 0; g < 13; g++) {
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
            var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
            var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
            var o: vec3f = vec3f(dot(u.xyz,rel),dot(v.xyz,rel),dot(w.xyz,rel));
            var d: vec3f = vec3f(dot(u.xyz,ray),dot(v.xyz,ray),dot(w.xyz,ray));
            var extent: vec3f = vec3f(u.w,v.w,w.w);
            if (i == i32(lo.w)) {
                var z: vec3f = o/extent.x;
                var bend: f32 = 0.08+0.14*uniforms.pitch;
                var b0: f32 = dot(z,d);
                var disc: f32 = sq(b0)-dot(z,z)+0.0058;
                if (disc >= 0.0) {
                    var tHub: f32 = (-b0-sqrt(disc))*extent.x;
                    if (tHub > 0.0 && tHub < best.x) { best = vec3f(tHub,f32(i),2.0); }
                }
                // z = bend * radius^2. Pick the root inside the axial slab.
                if (abs(d.z) < 0.0001) { continue; }
                var axisT: f32 = -z.z/d.z;
                var sectionXY: vec2f = z.xy+axisT*d.xy;
                var slope: f32 = 2.0*bend*dot(sectionXY,d.xy)-d.z;
                var c0: f32 = bend*dot(sectionXY,sectionXY);
                var det: f32 = sq(slope)-4.0*bend*dot(d.xy,d.xy)*c0;
                if (det > 0.0) {
                    var dist: f32 = axisT-2.0*c0/(slope-sign(d.z)*sqrt(det)+1e-8);
                    var xy: vec2f = z.xy+dist*d.xy;
                    var tVane: f32 = dist*extent.x;
                    if (tVane > 0.0 && tVane < best.x && dot(xy,xy) < 1.0) {
                        var local: f32 = chord(xy,textureLoad(poseTex,vec2i(0,i),0).w);
                        if (local <= 1.0) { best = vec3f(tVane,f32(i),local); }
                    }
                }
                // The lattice fits in a much narrower box than the swept disc.
                // Skip testing individual braces for rays outside the mast.
                var hub: vec3f = textureLoad(poseTex,vec2i(0,i),0).xyz;
                var foot: vec3f = hub+vec3f(0.09,0.0,0.38);
                var pad: vec3f = vec3f(extent.x*0.362+0.13,0.37,extent.x*0.34+0.13);
                var a0: vec3f = (vec3f(foot.x,-0.64,foot.z)-pad-eye)*inv;
                var b1: vec3f = (foot+pad-eye)*inv;
                var beginAt: vec3f = min(a0,b1);
                var endAt: vec3f = max(a0,b1);
                var tMin: f32 = max(0.0,max(beginAt.x,max(beginAt.y,beginAt.z)));
                if (tMin > min(best.x,min(endAt.x,min(endAt.y,endAt.z)))) { break; }
                continue;
            }
            var invLocal: vec3f = vec3f(1.0)/(d+vec3f(1e-8));
            var m: vec3f = -o*invLocal;
            var r: vec3f = abs(invLocal)*extent;
            var a: vec3f = m-r;
            var b: vec3f = m+r;
            var nearT: f32 = max(a.x,max(a.y,a.z));
            var farT: f32 = min(b.x,min(b.y,b.z));
            if (nearT > 0.0 && nearT < min(farT,best.x)) {
                best = vec3f(nearT,f32(i),farT-nearT);
            }
        }
    }
    return best;
}

// Parallel solar rays through an orthographic slice shared by surfaces and mist.
fn draw(pixel: vec2f) -> vec4f {
    var axis: vec3f = sun()/sun().z;
    var start: vec3f = vec3f((pixel-vec2f(256.0,128.0))*0.077,0.0)+axis*142.0;
    var hit: vec3f = trace(start,-sun(),174.0);
    return vec4f(142.0-hit.x*sun().z,hit.z,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
