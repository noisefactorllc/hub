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
    energy: f32,
    transit: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var binsTex: texture_2d<f32>;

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

fn trace(eye: vec3f, ray: vec3f, row: i32, start: f32, limit: f32, sunCell: vec2i) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var dir: vec3f = ray;
    var slope: vec2f = dir.xy/max(vec2f(0.000001),abs(dir.xy)+vec2f(max(dir.z,0.0)));
    var cell: vec2i = clamp(vec2i((slope+vec2f(1.0))*vec2f(48.0,32.0)),vec2i(0),vec2i(95,63));
    if (row == 128) { cell = sunCell; }
    for (var g: i32 = 0; g<9; g++) {
        var bits: vec4f = textureLoad(binsTex,cell+vec2i(96*g,row),0);
        if (dir.z<=0.0 && row<128) { bits = vec4f(16777215.0); }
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
                var slab: vec2f = clipSlabs(o,d,vec3f(u.w,v.w,w.w),vec2f(-1000.0,1000.0));
                if (center.w==18.0) {
                    // Plate and hot-driven rivets share the same local frame.
                    slab = clipSlabs(o,d,vec3f(u.w,v.w,0.414),vec2f(-1000.0,1000.0));
                    if (d.z>0.00001) {
                        var atPlate: f32 = (-0.411-o.z)/d.z;
                        var face: vec2f = o.xy+d.xy*atPlate;
                        var base: f32 = floor(face.y/0.237+0.5)*0.237;
                        var col: f32 = 2.0*step(0.0,face.x)-1.0;
                        for (var j0: i32 = 0; j0<2; j0++) {
                            var x: f32 = col*(0.392-f32(j0)*0.113);
                            var delta: vec3f = o-vec3f(x,base,-0.411);
                            var mid: f32 = -dot(delta,d)/dot(d,d);
                            var radial: vec3f = delta+d*mid;
                            var gap: f32 = 0.001936-dot(radial,radial);
                            if (gap<0.0 || abs(base)>3.13) { continue; }
                            var dt: f32 = sqrt(gap/dot(d,d));
                            if (mid-dt>start && mid-dt<slab.x) { slab = vec2f(mid-dt,mid+dt); }
                        }
                    }
                }
                if (center.w==16.0) {
                    var aa: f32 = dot(d.xz,d.xz);
                    var mid: f32 = -dot(o.xz,d.xz)/max(0.0000001,aa);
                    var radial: vec2f = o.xz+mid*d.xz;
                    var gap: f32 = u.w*u.w-dot(radial,radial);
                    if (gap<=0.0) { continue; }
                    var dt: f32 = sqrt(gap/max(0.0000001,aa));
                    slab = vec2f(max(mid-dt,slab.x),min(mid+dt,slab.y));
                }
                if (center.w==15.0 && slab.x<slab.y && slab.x<best.x) {
                    // Cut away the deep channels on both sides of the web.
                    var web: vec2f = clipSlabs(o,d,vec3f(u.w*0.29,v.w,w.w),vec2f(-1000.0,1000.0));
                    var flange: vec2f = clipSlabs(o-vec3f(0.0,0.0,w.w*0.879),d,vec3f(u.w,v.w,w.w*0.121),vec2f(-1000.0,1000.0));
                    var rear: vec2f = clipSlabs(o+vec3f(0.0,0.0,w.w*0.879),d,vec3f(u.w,v.w,w.w*0.121),vec2f(-1000.0,1000.0));
                    slab = vec2f(1000.0);
                    if (web.x>start && web.x<web.y) { slab = web; }
                    if (flange.x>start && flange.x<min(flange.y,slab.x)) { slab = flange; }
                    if (rear.x>start && rear.x<min(rear.y,slab.x)) { slab = rear; }
                }
                if (slab.x>start && slab.x<min(slab.y,best.x)) {
                    best = vec3f(slab.x,f32(i),slab.y-slab.x);
                }
            }
        }
    }
    return best;
}
fn sun() -> vec3f { return normalize(vec3f(-0.42,0.28,1.0)); }
// Parallel solar rays through an orthographic slice shared by surfaces and mist.
fn draw(pixel: vec2f) -> vec4f {
    var axis: vec3f = sun()/sun().z;
    var start: vec3f = vec3f((pixel-vec2f(256.0,128.0))*0.077,0.0)+axis*142.0;
    var hit: vec3f = trace(start,-axis,128,0.0,150.0,vec2i(pixel/8.0));
    return vec4f(142.0-hit.x,hit.z,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
