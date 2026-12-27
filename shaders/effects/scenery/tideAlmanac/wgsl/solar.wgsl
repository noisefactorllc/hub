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
    heave: f32,
    wash: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;

fn polar(a: f32) -> f32 { return 2.0*step(0.0,a)-1.0; }
fn sun() -> vec3f { return normalize(vec3f(0.739,0.367,1.0)); }

// The centre is specified as a half-integral column and an integer
// row. The nearest-site test and the ray walk use the same bisectors.
fn siteAt(p: vec2f) -> vec2f {
    var row: f32 = floor(p.y*1.15470054+0.5);
    var shift: f32 = fract(0.5*row);
    var site: vec2f = vec2f(floor(p.x-shift+0.5)+shift,row);
    var q: vec2f = p-vec2f(site.x,site.y*0.8660254);
    if (0.5*abs(q.x)+0.8660254*abs(q.y)>0.5) {
        site += vec2f(0.5*polar(q.x),polar(q.y));
    }
    return site;
}
fn centre(site: vec2f) -> vec2f { return vec2f(site.x,site.y*0.8660254); }
fn basalt(site: vec2f) -> vec4f {
    var key: vec2i = vec2i(floor(site)+vec2f(36.0,40.0));
    if (key.x<0 || key.x>=72 || key.y<0 || key.y>=80) { return vec4f(-97.0); }
    return textureLoad(poseTex,key,0);
}
fn sides(p: vec2f) -> vec3f {
    return vec3f(p.x,0.5*p.x+0.8660254*p.y,-0.5*p.x+0.8660254*p.y);
}

fn planeNormal(i: i32) -> vec3f {
    if (i==0) { return vec3f(1.0,0.0,0.0); }
    if (i==1) { return vec3f(0.5,0.0,0.8660254); }
    return vec3f(-0.5,0.0,0.8660254);
}
fn columns(eye: vec3f, ray: vec3f, start: f32, limit: f32, extended: bool) -> vec4f {
    var site: vec2f = siteAt(eye.xz+ray.xz*start);
    var speed: vec3f = sides(ray.xz);
    var outward: vec3f = 2.0*step(vec3f(0.0),speed)-vec3f(1.0);
    var inverse: vec3f = outward/max(vec3f(0.0000001),abs(speed));
    var z: f32 = start;
    for (var i: i32 = 0; i<144; i++) {
        if (z>=limit) { break; }
        if (site.x< -36.0 || site.x>35.51 || site.y< -40.0 || site.y>39.0) { break; }
        if (!extended && (site.x< -28.0 || site.x>27.51 || site.y< -4.0 || site.y>31.0)) { break; }
        if ((extended || ray.z>0.0) && i%4==0) {
            var reach: vec4f = textureLoad(boundsTex,vec2i(0,i32(site.y)+40),0);
            var bounds: vec2f = reach.xy;
            if (ray.z<0.0) { bounds = reach.zw; }
            if (ray.x>=0.0 && site.x>bounds.x+0.5) { break; }
            if (ray.y>=0.0 && eye.y+z*ray.y>bounds.y) { break; }
        }
        var rel: vec2f = eye.xz-centre(site);
        var q: vec3f = sides(rel);
        var exitAt: vec3f = (outward*0.5-q)*inverse;
        var end: f32 = min(exitAt.x,min(exitAt.y,exitAt.z));
        var b: vec4f = basalt(site);
        if (!extended && site.x<=-3.0 && site.y<=0.0) { b.x = -2.71; }
        if (b.x> -1.71 && eye.y+min(z*ray.y,end*ray.y)<b.x+0.071) {
            var nearFace: vec3f = (-outward*b.y-q)*inverse;
            var entry: f32 = max(nearFace.x,max(nearFace.y,nearFace.z));
            var farFace: vec3f = (outward*b.y-q)*inverse;
            var leave: f32 = min(limit,min(farFace.x,min(farFace.y,farFace.z)));
            var h: f32 = eye.y-b.x-dot(rel,b.zw);
            var v: f32 = ray.y-dot(ray.xz,b.zw);
            var top: f32 = -h*polar(v)/max(0.0000001,abs(v));
            if (v>0.0) { leave = min(leave,top); }
            if (extended && abs(v)<0.0000001 && h>0.0) { leave = entry; }
            var n: vec3f = vec3f(0.0,1.0,0.0);
            if (v<0.0 && top>entry) {
                entry = top;
                n = vec3f(-b.z,1.0,-b.w);
            } else {
                var face: i32 = 0;
                if (entry==nearFace.y) { face = 1; }
                if (entry==nearFace.z) { face = 2; }
                n = -outward[face]*planeNormal(face);
            }
            if (entry<leave && entry>start) {
                if (h+v*entry> -0.047) {
                    var cap: vec3f = vec3f(-b.z,1.0,-b.w);
                    for (var j: i32 = 0; j<3; j++) {
                        for (var k: i32 = 0; k<2; k++) {
                            var s: f32 = 2.0*f32(k)-1.0;
                            var bevel: f32 = 0.009+0.031*fract(37.31*b.y+141.37*b.z+0.713*f32(j)+0.13*s);
                            var dv: f32 = v+s*speed[j];
                            var cut: f32 = (b.y-bevel-s*q[j]-h)*polar(dv)/max(0.0000001,abs(dv));
                            if (dv<0.0 && cut>entry) {
                                entry = cut;
                                n = cap+planeNormal(j)*s;
                            }
                            if (dv>=0.0) { leave = min(leave,cut); }
                        }
                    }
                }
                if (entry<leave) { return vec4f(normalize(n),entry); }
            }
        }
        if (end==exitAt.x) { site.x += outward.x; }
        else if (end==exitAt.y) { site += outward.y*vec2f(0.5,1.0); }
        else { site += outward.z*vec2f(-0.5,1.0); }
        z = end;
    }
    return vec4f(0.0,0.0,0.0,limit);
}
// Shared orthographic view from the low sun.
fn draw(pixel: vec2f) -> vec4f {
    var axis: vec3f = sun()/sun().z;
    if (pixel.y>=256.0) {
        // Wide sun frame on the return side, with one more open
        // row behind every visible stack so a miss cannot shade it.
        var origin: vec2f = (pixel-vec2f(0.0,256.0))*vec2f(0.13671875,0.15625)-vec2f(56.5,14.0);
        var eye: vec3f = vec3f(origin,0.0)+axis*33.1;
        var start: f32 = max(0.01,(eye.x-34.91)/axis.x);
        var hit: vec4f = columns(eye,-axis,start,68.5,true);
        return vec4f(hit.xyz,eye.z-hit.w);
    }
    if (pixel.x>=512.0) { return vec4f(0.0,0.0,0.0,-97.0); }
    var base: vec3f = vec3f((pixel-vec2f(256.0,128.0))*0.061+vec2f(-4.0,2.0),9.0);
    var eye: vec3f = base+axis*17.41;
    var start: f32 = max(0.01,(eye.x-27.0)/axis.x);
    var hit: vec4f = columns(eye,-axis,start,30.0,false);
    return vec4f(hit.xyz,eye.z-hit.w);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
