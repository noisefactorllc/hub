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
    scan: f32,
    ion: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var partTex: texture_2d<f32>;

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

fn fbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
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

fn loopTime() -> f32 { return 6.28318530718*fract(uniforms.time); }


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

fn shotEye() -> vec3f {
    var t: f32 = loopTime();
    return vec3f(-0.27+1.713*(uniforms.travel-0.5),1.113+0.484*(uniforms.altitude-0.5)+0.051*sin(t),-2.01+1.71*(uniforms.approach-0.5));
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),6.0);
    // Keep the moving eye clear of the bog and its rising outer ridges.
    var front: f32 = max(0.0,eye.z);
    var side: f32 = max(0.0,abs(eye.x)-4.77-1.13*front);
    var reach: f32 = front+length(vec2f(max(0.0,-eye.z-2.9),0.88*side));
    var clearance: f32 = 0.71+0.81*smoothstep(0.0,2.1,reach)+6.67*smoothstep(11.0,54.0,reach);
    if (eye.y<clearance+0.1) { eye.y = clearance+0.01/(clearance+0.2-eye.y); }
    return eye;
}

fn viewRay(uv: vec2f) -> vec3f {
    var portrait: f32 = 1.0-smoothstep(0.711,1.493,uniforms.resolution.x/uniforms.resolution.y);
    var film: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.211);
    film = turn(film,0.0063*sin(2.0*loopTime()+0.13));
    var yz: vec2f = turn(vec2f(film.y,1.011-0.061*portrait),-0.191+0.027*(uniforms.altitude-0.5)-0.039*portrait);
    var xz: vec2f = turn(vec2f(film.x,yz.y),0.072*(uniforms.travel-0.5)+0.317*portrait);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}

// Slope bins are local to a station. Reflection uses a virtual
// camera beneath the bog and an independently projected set of bins.
fn stationWindow(eye: vec3f, d: i32) -> vec3f {
    var base: vec4f = textureLoad(poseTex,vec2i(3,d),0);
    var q: vec3f = base.xyz-eye;
    var scale: f32 = base.w/0.316;
    q.z = max(0.00001,abs(q.z));
    return vec3f((q.xy+vec2f(0.0,1.13*scale))/q.z,scale/q.z);
}
fn draw(pixel: vec2f) -> vec4f {
    var row: i32 = i32(pixel.y)/48;
    var d: i32 = (row/2)%6;
    var eye: vec3f = camera();
    if (row>=12) { eye.y = -eye.y; }
    var window: vec3f = stationWindow(eye,d);
    var tile: vec2f = floor(pixel)-vec2f(0.0,48.0*f32(row));
    var lo: vec2f = window.xy+(tile-vec2f(24.0))*(0.09167*window.z);
    var hi: vec2f = lo+vec2f(0.091672*window.z);
    if (!rigChanged()) {
        if (tile.x==0.0) { lo.x = -8.0; }
        if (tile.y==0.0) { lo.y = -8.0; }
        if (tile.x==47.0) { hi.x = 8.0; }
        if (tile.y==47.0) { hi.y = 8.0; }
    }
    var fac: vec2f = max(abs(lo),abs(hi));
    var expand: vec2f = sqrt(vec2f(1.0)+fac*fac);
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane<4; lane++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<20; j++) {
            var i: i32 = 160*d+(row%2)*80+lane*20+j;
            var rod: vec4f = textureLoad(partTex,vec2i(0,i),0);
            var a: vec3f = rod.xyz-eye;
            var b: vec3f = textureLoad(partTex,vec2i(1,i),0).xyz-eye;
            if (rigChanged()) {
                // A rod across the eye plane belongs to both hemispheres.
                // Fold the other rods just as the station lookup folds rays.
                var guard: f32 = rod.w+0.001+0.000001*length(max(abs(a),abs(b)));
                if (a.z*b.z<=0.0 || min(abs(a.z),abs(b.z))<=guard) {
                    bits = bits | (1u<<u32(j));
                    continue;
                }
                a.z = abs(a.z);
                b.z = abs(b.z);
            }
            var e: vec2f = (rod.w+0.001)*expand;
            var u: vec2f = min(a.xy-hi*a.z,b.xy-hi*b.z);
            var v: vec2f = max(a.xy-lo*a.z,b.xy-lo*b.z);
            // Outermost cells receive every slope beyond the window.
            // Only their inward-facing planes can reject a rod.
            if (rigChanged()) {
                if (tile.x==0.0) { v.x = 0.0; }
                if (tile.y==0.0) { v.y = 0.0; }
                if (tile.x==47.0) { u.x = 0.0; }
                if (tile.y==47.0) { u.y = 0.0; }
            }
            var err: vec2f = max(u,-v);
            if (err.x<e.x && err.y<e.y) { bits = bits | (1u<<u32(j)); }
        }
        words[lane] = f32(bits);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
