// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    azure: f32,
    dunes: f32,
    breach: f32,
    lift: f32,
    gilt: f32,
    sunburst: f32,
    spindrift: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var poseTex: texture_2d<f32>;
@group(0) @binding(2) var boundsTex: texture_2d<f32>;

fn lap() -> f32 { return 6.28318530718*fract(uniforms.time); }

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

fn chinaView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = lap();
    var sway: f32 = 0.67*sin(2.0*t)+0.12*sin(5.0*t);
    return vec3f(sway+1.358*(uniforms.approach-0.5),1.306+1.06*(uniforms.altitude-0.5)+0.085*sin(3.0*t),0.0);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.0);
    // Clear the salt envelope along the track and over the high lateral banks.
    var route: f32 = 0.09817477*(eye.z+64.0*fract(uniforms.travel));
    var trail: f32 = 2.83*sin(3.0*route+0.51)+0.811*cos(5.0*route+0.31);
    var bound: f32 = 0.71+(0.37+0.73*uniforms.dunes)*0.558*smoothstep(0.39,4.73,abs(eye.x-trail)+0.17);
    bound += (0.36+1.23*uniforms.dunes)*1.784*smoothstep(2.21,10.91,abs(eye.x)+2.0);
    eye.y = max(eye.y,mix(min(bound,shotOrigin().y),bound,chinaView()));
    return eye;
}

fn daylight() -> vec3f {
    return normalize(vec3f(0.817+0.134*sin(lap()),0.553+0.023*cos(lap()),1.0));
}

// Clip the full box of each chip to both the eye's frustum and the
// sun's orthographic grid. Pack complete membership in exact float words.
fn overlaps(a: vec3f, b: vec3f, lo: vec2f, hi: vec2f, axis: vec3f, light: bool) -> bool {
    if (light) {
        var first: vec2f = a.xz-b.y*axis.xz;
        var last: vec2f = b.xz-a.y*axis.xz;
        return first.x<=hi.x && first.y<=hi.y && last.x>=lo.x && last.y>=lo.y;
    }
    var nearZ: f32 = max(0.0,max(a.z,-b.z));
    var farZ: f32 = max(b.z,-a.z);
    var start: vec2f = lo*nearZ;
    var stop: vec2f = lo*farZ;
    var x: vec2f = b.xy*(vec2f(1.0)-abs(lo))-min(start,stop);
    var y: vec2f = max(hi*nearZ,hi*farZ)-a.xy*(vec2f(1.0)-abs(hi));
    return min(min(x.x,x.y),min(y.x,y.y))>= -0.00091;
}
fn draw(pixel: vec2f) -> vec4f {
    var address: vec2i = vec2i(floor(pixel));
    var light: bool = address.y>=64;
    var periodic: bool = chinaView()>0.0;
    var copyZ: f32 = 0.0;
    if (address.x>=320) {
        if (!periodic) { return vec4f(0.0); }
        copyZ = 64.0;
    }
    var tile: vec2f = vec2f(f32(address.x%80),f32(address.y%64));
    var lo: vec2f = tile/vec2f(40.0,32.0)-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0/40.0,1.0/32.0);
    var axis: vec3f = daylight();
    axis = axis/axis.y;
    var eye: vec3f = camera();
    if (light) {
        eye = vec3f(0.0,0.0,eye.z);
        lo = tile-vec2f(40.0,13.0);
        if (periodic) { lo.y -= 19.0; }
        hi = lo+vec2f(1.0);
        if (address.x%80==0) { lo.x = -1000.0; }
        if (address.x%80==79) { hi.x = 1000.0; }
        if (address.y==64) { lo.y = -1000.0; }
        if (address.y==127) { hi.y = 1000.0; }
    }
    var words: vec4f = vec4f(0.0);
    var startGroup: i32 = ((address.x%320)/80)*8;
    for (var lane: i32 = 0; lane<4; lane++) {
        var bits: u32 = 0u;
        for (var halfWord: i32 = 0; halfWord<2; halfWord++) {
            var g: i32 = startGroup+2*lane+halfWord;
            if (g>=31) { break; }
            var a: vec3f = textureLoad(boundsTex,vec2i(0,g),0).xyz-eye;
            var b: vec3f = textureLoad(boundsTex,vec2i(1,g),0).xyz-eye;
            // When a cluster spans a wrap boundary its members can occupy
            // either period. Test the translated bounds of both fragments.
            var found: bool = false;
            if (periodic) {
                var frontShift: f32 = 64.0*floor((a.z+4.0)/64.0)+copyZ;
                var backShift: f32 = 64.0*floor((b.z+4.0)/64.0)+copyZ;
                if (backShift!=frontShift) {
                    var delta: vec3f = vec3f(0.0,0.0,backShift);
                    found = backShift-frontShift>64.0 || overlaps(a-delta,b-delta,lo,hi,axis,light);
                }
                a.z -= frontShift;
                b.z -= frontShift;
            }
            if (!found && !overlaps(a,b,lo,hi,axis,light)) { continue; }
            for (var j: i32 = 0; j<12; j++) {
                var i: i32 = g*12+j;
                var p: vec3f = textureLoad(poseTex,vec2i(0,i),0).xyz-eye;
                var u: vec4f = textureLoad(poseTex,vec2i(1,i),0);
                var v: vec4f = textureLoad(poseTex,vec2i(2,i),0);
                var w: vec4f = textureLoad(poseTex,vec2i(3,i),0);
                var extent: vec3f = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*w.w+vec3f(0.002);
                if (periodic) {
                    p.z -= 64.0*floor((p.z+4.0)/64.0)+copyZ;
                    if (abs(p.z)>53.01+extent.z) { continue; }
                }
                if (overlaps(p-extent,p+extent,lo,hi,axis,light)) { bits = bits | (1u<<u32(12*halfWord+j)); }
            }
        }
        words[lane] = f32(bits);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
