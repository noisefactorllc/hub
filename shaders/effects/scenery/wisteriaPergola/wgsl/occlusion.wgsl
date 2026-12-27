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
@group(0) @binding(2) var latticeTex: texture_2d<f32>;

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }

// Only integral row names come through here. Division followed by
// fract can round a row down by one after the walk wraps.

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
fn vineView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn walk() -> f32 {
    if (!rigChanged()) { return 24.0*fract(uniforms.travel); }
    var advance: f32 = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5).z;
    return 24.0*fract(uniforms.travel+advance/24.0);
}

fn bendX(z: f32) -> f32 {
    var a: f32 = z*0.2617993878;
    return 1.117*sin(a)-0.351*cos(2.0*a+0.45);
}

fn shotOrigin() -> vec3f {
    var t: f32 = clockPhase();
    return vec3f(bendX(walk())+0.72*(uniforms.drift-0.5)+0.055*sin(t),1.48+0.032*cos(2.0*t),0.0);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    var spine: f32 = bendX(walk());
    var lateral: f32 = eye.x-spine;
    var reach: f32 = 0.82+0.77*smoothstep(4.0,5.9,eye.y);
    var edge: f32 = max(0.0,abs(lateral)-0.62);
    eye.x = spine+sign(lateral)*(min(0.62,abs(lateral))+edge*reach/(reach+edge));
    eye.y = clamp(eye.y+1.18*smoothstep(2.31,3.89,eye.y),0.4,10.0);
    eye.z = 0.0;
    return eye;
}


// The side sectors receive Z as a slope. Fold its interval into the
// nearest periodic garden. Axial sectors can straddle two whole bays.
fn overlapsBay(p: vec3f, r: vec3f, face: i32, heading: f32, lo: vec2f, hi: vec2f) -> bool {
    if (face==0) {
        var z: f32 = p.z*heading;
        if (z+r.z<0.0) { z+=24.0; }
        if (z+r.z>=24.0) { z-=24.0; }
        for (var j: i32 = 0; j<2; j++) {
            var nearT: f32 = max(0.0,z-r.z);
            var farT: f32 = min(24.0,z+r.z);
            var low: vec2f = min(lo*nearT,lo*farT);
            var high: vec2f = max(hi*nearT,hi*farT);
            if (p.x+r.x>=low.x && p.y+r.y>=low.y && p.x-r.x<=high.x && p.y-r.y<=high.y) { return true; }
            if (z>r.z) { break; }
            z+=24.0;
        }
        return false;
    }
    var q: vec3f = p.yzx;
    var radius: vec3f = r.yzx;
    if (face==2) { q=p.zxy; radius=r.zxy; }
    var nearT: f32 = max(0.0,heading*q.z-radius.z);
    var farT: f32 = heading*q.z+radius.z;
    if (farT<=0.0) { return false; }
    var low: vec2f = min(lo*nearT,lo*farT)-radius.xy;
    var high: vec2f = max(hi*nearT,hi*farT)+radius.xy;
    var shiftZ: f32 = 24.0*floor((0.5*(low.y+high.y)-q.y)/24.0+0.5);
    if (face==1) {
        return q.x>=low.x && q.x<=high.x && q.y+shiftZ>=low.y && q.y+shiftZ<=high.y;
    }
    shiftZ=24.0*floor((0.5*(low.x+high.x)-q.x)/24.0+0.5);
    return q.y>=low.y && q.y<=high.y && q.x+shiftZ>=low.x && q.x+shiftZ<=high.x;
}

// Four exact 24-bit candidate sets per tile, two garden rows per
// texel. Open the outer tile edges for extra-wide and portrait lenses.
fn draw(pixel: vec2f) -> vec4f {
    var layer: i32 = i32(pixel.y)/48;
    var tile: vec2f = vec2f(floor(pixel.x)-40.0,floor(pixel.y)-f32(48*layer)-24.0);
    var lo: vec2f = tile*vec2f(0.0625,0.0625)-vec2f(0.0003);
    var hi: vec2f = lo+vec2f(0.0631,0.0631);
    if (tile.x<=-40.0) { lo.x=-256.0; }
    if (tile.x>=39.0) { hi.x=256.0; }
    if (tile.y<=-24.0) { lo.y=-256.0; }
    if (tile.y>=23.0) { hi.y=256.0; }

    var signedTiles: bool = vineView()>0.0;
    var face: i32 = i32(pixel.x)/26;
    var heading: f32 = 1.0;
    if (signedTiles) {
        if (face>2) { return vec4f(0.0); }
        var cell: vec2f = floor(pixel)-vec2f(f32(face*26),f32(layer*48));
        if (cell.y>=24.0) { cell.y-=24.0; heading=-1.0; }
        lo=cell/vec2f(13.0,12.0)-vec2f(1.0003);
        hi=lo+vec2f(1.0/13.0,1.0/12.0)+vec2f(0.0006);
    }
    var eye: vec3f = camera();
    var a: u32 = 0u;
    var b: u32 = 0u;
    var c: u32 = 0u;
    var d: u32 = 0u;
    for (var j: i32 = 0; j<96; j++) {
        var mid: vec3f = vec3f(0.0);
        var rad: vec3f = vec3f(0.0);
        if (layer<24) {
            var id: i32 = layer*96+j;
            var p: vec4f = textureLoad(sprigsTex,vec2i(0,id),0);
            var q: vec4f = textureLoad(sprigsTex,vec2i(1,id),0);
            mid = p.xyz+vec3f(0.0,0.5*q.y,0.0);
            var tie: f32 = textureLoad(sprigsTex,vec2i(2,id),0).z;
            mid += vec3f(0.5*tie,0.0,0.5*tie*q.z);
            var halfW: f32 = 0.5*(q.x+abs(tie))+abs(q.w)+0.019;
            rad = vec3f(halfW,0.5*abs(q.y),halfW*abs(q.z));
            if (signedTiles) {
                rad.z=0.5*q.x+(abs(q.w)+0.019+0.5*abs(tie))*abs(q.z);
            }

        } else {
            var id: i32 = (layer-24)*96+j;
            var piece: vec4f = textureLoad(latticeTex,vec2i(0,id),0);
            mid = piece.xyz;
            var u: vec4f = textureLoad(latticeTex,vec2i(1,id),0);
            var v: vec4f = textureLoad(latticeTex,vec2i(2,id),0);
            var w: vec4f = textureLoad(latticeTex,vec2i(3,id),0);
            rad = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*w.w;
            if (signedTiles && piece.w==3.0) {
                var bough: vec3f = vec3f(2.31,1.981,2.31)*vineView();
                var low: vec3f = min(mid-rad,mid+w.xyz*w.w-bough);
                var high: vec3f = max(mid+rad,mid+w.xyz*w.w+bough);
                mid=0.5*(low+high);
                rad=0.5*(high-low);
            }
        }
        var member: bool = false;
        if (signedTiles) {
            member=overlapsBay(mid-eye,rad+vec3f(0.002),face,heading,lo,hi);
        } else {
            var s: vec3f = mid-eye-rad-vec3f(0.002);
            var t: vec3f = mid-eye+rad+vec3f(0.002);
            if (t.z<=0.0) { continue; }
            var l: vec2f = lo*max(0.0,s.z);
            var h: vec2f = hi*max(0.0,s.z);
            var low: vec2f = min(l,lo*t.z);
            var high: vec2f = max(h,hi*t.z);
            if (t.x<low.x || t.y<low.y || s.x>high.x || s.y>high.y) { continue; }
            member = true;
        }
        if (!member) { continue; }
        var bit: u32 = 1u << u32(j%24);
        if (j<24) { a |= bit; }
        else if (j<48) { b |= bit; }
        else if (j<72) { c |= bit; }
        else { d |= bit; }
    }
    return vec4f(f32(a),f32(b),f32(c),f32(d));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
