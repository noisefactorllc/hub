// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    fan: f32,
    sunrise: f32,
    luster: f32,
    chop: f32,
    salinity: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;
@group(0) @binding(3) var binsTex: texture_2d<f32>;

fn sun() -> vec3f { return normalize(vec3f(0.234,0.042+0.137*uniforms.sunrise,1.0)); }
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

fn cutCrystal(o: vec3f, d: vec3f, ext: vec3f) -> vec2f {
    var span: vec2f = clipSlabs(o,d,ext,vec2f(-4096.0,4096.0));
    if (span.y<=max(span.x,0.0)) { return span; }
    var face: vec3f = vec3f(0.74*o.x+o.z,0.74*o.x-o.z,o.y+o.x*0.64+o.z*0.46);
    var rate: vec3f = vec3f(0.74*d.x+d.z,0.74*d.x-d.z,d.y+d.x*0.64+d.z*0.46);
    var halfSize: vec3f = vec3f(vec2f(0.55*ext.x+0.74*ext.z),ext.y-0.31*ext.x);
    return clipSlabs(face,rate,halfSize,span);
}
fn traceSun(eye: vec3f, ray: vec3f, limit: f32, cell: vec2i, firstGroup: i32, endGroup: i32) -> vec3f {
    var best: vec3f = vec3f(limit,-1.0,0.0);
    var start: f32 = 0.0;
    var row: i32 = 128;
    for (var g: i32 = firstGroup; g<endGroup; g++) {
        var bits: vec4f = textureLoad(binsTex,cell+vec2i(96*g,row),0);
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
                var slab: vec2f = cutCrystal(o,d,vec3f(u.w,v.w,w.w));
                if (slab.x>start && slab.x<min(slab.y,best.x)) {
                    best = vec3f(slab.x,f32(i),slab.y-slab.x);
                }
            }
        }
    }
    return best;
}

// Parallel rays captured in the sun frame.
fn draw(pixel: vec2f) -> vec4f {
    var axis: vec3f = sun()/sun().z;
    var start: vec3f = vec3f((pixel-vec2f(256.0,128.0))*0.077,0.0)+axis*142.0;
    var cell: vec2i = vec2i(pixel/8.0);
    var hit: vec3f = traceSun(start,-axis,150.0,cell,0,4);
    // Preserve the two original channels, including the old miss depth.
    // The extended frame uses a sentinel behind the furthest rear fan.
    var limit: f32 = 462.0;
    if (hit.y>=0.0) { limit = hit.x; }
    var extra: vec3f = traceSun(start,-axis,limit,cell,4,8);
    var origin: vec3f = vec3f((pixel-vec2f(256.0,128.0))*0.308,0.0)+axis*142.0;
    var tile: vec2i = vec2i(pixel/vec2f(16.0,8.0))+vec2i(64,0);
    var outer: vec3f = traceSun(origin,-axis,462.0,tile,0,8);
    return vec4f(142.0-hit.x,hit.z,142.0-extra.x,142.0-outer.x);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
