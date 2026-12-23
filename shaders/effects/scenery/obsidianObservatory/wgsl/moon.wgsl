// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    orbit: f32,
    track: f32,
    altitude: f32,
    starlight: f32,
    lamps: f32,
    brass: f32,
    polish: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var binsTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

fn sq(a: f32) -> f32 { return a*a; }

fn meridian() -> f32 { return 1.023-0.493*(uniforms.track-0.5); }
fn radial(az: f32) -> vec3f { return vec3f(sin(az),0.0,cos(az)); }

fn moonAxis() -> vec3f { return normalize(0.95*radial(meridian())+vec3f(0.0,1.0,0.0)); }

// Both the wall lining and the furniture use the same wrapped bay index.

fn reciprocal(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.000001));
}
fn clipSlabs(o: vec3f, d: vec3f, ext: vec3f, span: vec2f) -> vec2f {
    var inv: vec3f = reciprocal(d);
    var a: vec3f = (-ext-o)*inv;
    var b: vec3f = (ext-o)*inv;
    var enter: vec3f = min(a,b);
    var leave: vec3f = max(a,b);
    return vec2f(max(max(enter.x,enter.y),max(enter.z,span.x)),min(min(leave.x,leave.y),min(leave.z,span.y)));
}

// A finite circular groove leaves its inner rim visible through the bore.
fn surface(o: vec3f, d: vec3f, size: vec3f, kind: i32, start: f32, limit: f32) -> f32 {
    var cut: vec2f = clipSlabs(o,d,size,vec2f(-100.0,100.0));
    if (cut.x>=min(cut.y,limit) || cut.y<=start) { return limit; }
    if (kind==5) {
        var q: vec3f = vec3f((o.x+o.z)*0.707106781,o.y,(o.x-o.z)*0.707106781);
        var v: vec3f = vec3f((d.x+d.z)*0.707106781,d.y,(d.x-d.z)*0.707106781);
        cut = clipSlabs(q,v,size,cut);
    } else if (kind==4) {
        var m: f32 = -dot(o,d);
        var delta: vec3f = o+m*d;
        var disc: f32 = sq(size.x)-dot(delta,delta);
        if (disc<0.0) { return limit; }
        cut = vec2f(m-sqrt(disc),m+sqrt(disc));
    } else if (kind>=2) {
        var a: f32 = max(0.00000001,dot(d.xz,d.xz));
        var m: f32 = -dot(o.xz,d.xz)/a;
        var delta: vec2f = o.xz+m*d.xz;
        var b: f32 = dot(delta,delta);
        var disc: f32 = sq(size.x)-b;
        if (disc<0.0) { return limit; }
        var span: f32 = sqrt(disc/a);
        cut = vec2f(max(m-span,cut.x),min(m+span,cut.y));
        if (kind==3) {
            var gap: f32 = sq(size.x*0.906)-b;
            if (gap>0.0) {
                var inner: f32 = sqrt(gap/a);
                if (cut.x>=m-inner && cut.x<m+inner) { cut.x = m+inner; }
            }
        }
    }
    if (cut.x>start && cut.x<cut.y) { return min(cut.x,limit); }
    return limit;
}
fn closest(eye: vec3f, ray: vec3f, uv: vec2f, row: i32, start: f32, limit: f32) -> vec2f {
    var best: vec2f = vec2f(limit,-1.0);
    var cell: vec2i = clamp(vec2i(uv*vec2f(80.0,48.0)),vec2i(0),vec2i(79,47));
    for (var g: i32 = 0; g<8; g++) {
        var bits: vec4f = textureLoad(binsTex,cell+vec2i(80*g,row),0);
        if (dot(bits,vec4f(1.0))<0.5) { continue; }
        for (var lane: i32 = 0; lane<4; lane++) {
            var mask: u32 = u32(bits[lane]);
            for (var j: i32 = 0; j<24; j++) {
                if (mask==0u) { break; }
                var first: u32 = mask & (~mask+1u);
                mask = mask & (mask-1u);
                var i: i32 = 96*g+24*lane+i32(bitcast<u32>(f32(first))>>23u)-127;
                var center: vec4f = textureLoad(boundsTex,vec2i(0,i),0);
                var rel: vec3f = eye-center.xyz;
                var box: vec3f = textureLoad(boundsTex,vec2i(1,i),0).xyz;
                var test: vec2f = clipSlabs(rel,ray,box,vec2f(start,best.x));
                if (test.y<=test.x) { continue; }
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var o: vec3f = vec3f(dot(rel,u.xyz),dot(rel,v.xyz),dot(rel,w.xyz));
                var d: vec3f = vec3f(dot(ray,u.xyz),dot(ray,v.xyz),dot(ray,w.xyz));
                // The round sleeves of each newel overlap. Intersect their shared
                // cylinder in one basis so equal depths keep the same material.
                if ((i>=216 && i<240) || (i>=360 && i<384)) {
                    o = rel;
                    d = ray;
                }
                var t: f32 = surface(o,d,vec3f(u.w,v.w,w.w),i32(center.w)/10,start,best.x);
                if (t<best.x) { best = vec2f(t,f32(i)); }
            }
        }
    }
    return best;
}
// The slit casts a narrow shaft onto the mounting and the stone.
fn draw(uv: vec2f) -> vec4f {
    var axis: vec3f = moonAxis();
    var foot: vec2f = (uv-vec2f(0.5))*20.0;
    var eye: vec3f = vec3f(foot.x,0.0,foot.y)+axis*(9.0/axis.y);
    var hit: vec2f = closest(eye,-axis,uv,96,0.0,16.0);
    return vec4f(9.0-axis.y*hit.x,0.0,0.0,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
