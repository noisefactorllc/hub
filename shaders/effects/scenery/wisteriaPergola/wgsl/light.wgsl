// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    blossom: f32,
    sunbeams: f32,
    breeze: f32,
    moss: f32,
    petals: f32,
    drift: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sprigsTex: texture_2d<f32>;
@group(0) @binding(2) var gardenTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn residue(x: f32, p: f32) -> f32 { return x-p*floor(x/p); }
// Only integral row names come through here. Division followed by
// fract can round a row down by one after the walk wraps.
fn wrap(z: f32) -> f32 { return z-24.0*floor((z+0.5)/24.0); }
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

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
fn walk() -> f32 {
    if (!rigChanged()) { return 24.0*fract(uniforms.travel); }
    var advance: f32 = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5).z;
    return 24.0*fract(uniforms.travel+advance/24.0);
}

fn bendX(z: f32) -> f32 {
    var a: f32 = z*0.2617993878;
    return 1.117*sin(a)-0.351*cos(2.0*a+0.45);
}

fn sun() -> vec3f { return normalize(vec3f(0.883,1.0,0.937)); }

fn field(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    var y: f32 = i.y-period*floor(i.y/period);
    var z: f32 = y+1.0;
    if (z>=period) { z=0.0; }
    return mix(mix(hashCell(vec2i(vec2f(i.x,y))),hashCell(vec2i(vec2f(i.x+1.0,y))),f.x),
               mix(hashCell(vec2i(vec2f(i.x,z))),hashCell(vec2i(vec2f(i.x+1.0,z))),f.x),f.y);
}
fn periodic(p: vec2f, freq: f32) -> f32 { return field(p*freq,24.0*freq); }

fn filtergarden(uv: vec2f) -> vec4f {
    var q: vec2f = uv*vec2f(1024.0,320.0)-vec2f(0.5);
    var a: vec2i = vec2i(floor(q));
    var f: vec2f = fract(q);
    var y: i32 = a.y;
    var z: i32 = a.y+1;

    var l: vec4f = textureLoad(gardenTex,vec2i(a.x,y),0);
    var r: vec4f = textureLoad(gardenTex,vec2i(a.x+1,y),0);
    var s: vec4f = textureLoad(gardenTex,vec2i(a.x,z),0);
    var t: vec4f = textureLoad(gardenTex,vec2i(a.x+1,z),0);
    return mix(mix(l,r,f.x),mix(s,t,f.x),f.y);
}
fn atlas(kind: f32, uv: vec2f) -> vec4f {
    var coord: vec2f = vec2f(96.0*kind,0.0)+uv*vec2f(96.0,320.0);
    if (kind>=6.0) {
        var i: f32 = kind-6.0;
        var cell: vec2f = vec2f(residue(i,2.0),floor(i*0.5));
        coord = vec2f(576.0,0.0)+(cell+vec2f(uv.x,1.0-uv.y))*vec2f(224.0,160.0);
    }
    return filtergarden(clamp(coord,vec2f(0.5),vec2f(1023.49,319.49))/vec2f(1024.0,320.0));
}
// Project the overhead trellis and drooping blossoms onto a periodic
// light field. Points along one shaft share the same intercept.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(512.0,0.0))/36.0;
    var flank: f32 = max(0.0,abs(p.x)-7.0);
    p.x += sign(p.x)*0.73*flank*flank;
    var towards: vec2f = sun().xz/sun().y;
    var ceiling: vec2f = p+towards*3.19;
    var z: f32 = ceiling.y;
    var x: f32 = abs(ceiling.x-mix(bendX(3.0*floor(z/3.0)),bendX(3.0*floor(z/3.0)+3.0),fract(z/3.0)));
    var joist: f32 = abs(fract(z/3.0+0.5)-0.5)*3.0;
    var rafter: f32 = abs(fract(x/1.09+0.5)-0.5)*1.09;
    var bar: f32 = abs(fract(z/0.75+0.5)-0.5)*0.75;
    var frame: f32 = smoothstep(0.117,0.247,joist)*smoothstep(0.041,0.139,rafter)*smoothstep(0.031,0.079,bar);
    var beam: f32 = mix(frame,1.0,smoothstep(2.219,2.41,x));
    var leaves: f32 = periodic(ceiling,2.0)+0.71*periodic(ceiling,6.0)+0.49*periodic(ceiling,16.0);
    var gap: f32 = smoothstep(0.73,1.45,leaves);
    var opening: f32 = smoothstep(0.23,0.73,periodic(vec2f(ceiling.x*0.61,z),0.5));
    var sunlit: f32 = mix(0.13,1.0,opening)*gap;
    var transmission: f32 = 1.0;
    if (x<3.93) {
        for (var k: i32 = 0; k < 2; k++) {
            var layer: f32 = floor(z)-f32(k);
            var row: i32 = i32(wrap(layer-floor(walk())));
            for (var j: i32 = 0; j < 13; j++) {
                var i: i32 = row*96+(17*j)%96;
                var root: vec4f = textureLoad(sprigsTex,vec2i(0,i),0);
                var h: f32 = (layer+fract(root.z+walk())-p.y)/towards.y;
                if (abs(root.x-p.x-h*towards.x)>1.071) { continue; }
                var axis: vec4f = textureLoad(sprigsTex,vec2i(1,i),0);
                var v: f32 = (h-root.y)/axis.y;
                var tint: vec4f = textureLoad(sprigsTex,vec2i(2,i),0);
                var flex: f32 = axis.w*v*v+0.019*sin(tint.w+4.71*v)*v;
                var lead: f32 = min(0.211,0.41*abs(tint.z));
                flex += tint.z*(1.0-smoothstep(0.0,0.039+lead,v));
                var u: f32 = (p.x+h*towards.x-root.x-flex)/axis.x+0.5;
                if (min(u,v)<0.0 || max(u,v)>1.0) { continue; }
                transmission *= 1.0-0.67*atlas(root.w,vec2f(u,max(0.0,v-lead)/(1.0-lead))).w;
            }
        }
    }
    return vec4f(sunlit*beam*transmission,opening,beam,gap);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
