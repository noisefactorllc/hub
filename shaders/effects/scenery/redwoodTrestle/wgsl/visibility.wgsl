// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    mist: f32,
    foliage: f32,
    water: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bowerTex: texture_2d<f32>;
@group(0) @binding(2) var frondsTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }

// Gently meandering coastal redwood ravine creek centerline.
fn creekCenterX(pzLin: f32) -> f32 {
    var a: f32 = pzLin * (TAU / PERIOD_Z);
    return 0.72 * sin(a) - 0.28 * cos(2.0 * a + 0.6);
}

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

fn timberView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}


fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn shotOrigin() -> vec3f {
    var t: f32 = TAU*fract(uniforms.time);
    var zScroll: f32 = fract(uniforms.travel)*PERIOD_Z;
    var swayX: f32 = (sat(uniforms.drift)-0.5)*1.45+0.14*sin(t);
    var altY: f32 = 1.27+(sat(uniforms.altitude)-0.5)*0.75+0.04*cos(2.0*t);
    return vec3f(creekCenterX(zScroll)+swayX,altY,zScroll);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.0);
    var center: f32 = creekCenterX(eye.z);
    var lateral: f32 = eye.x-center;
    var beyond: f32 = max(0.0,abs(lateral)-1.85);
    var crossBank: f32 = min(1.85,abs(lateral))+beyond/(1.0+0.23*beyond);
    eye.x = center+sign(lateral)*crossBank;
    var floorY: f32 = 0.43+0.47*smoothstep(0.69,2.0,crossBank)+1.9*smoothstep(1.8,4.97,crossBank)+3.5*smoothstep(4.5,7.13,crossBank);
    eye.y = max(eye.y,mix(0.39,floorY,timberView()));
    return eye;
}
// Cull entire families in slope space. The pencil through a tile is bounded
// by its slopes at both depth endpoints. Keep partially overlapping cells.

// Use the first repeat that can reach the ray. The edge of a frond
// may cross the eye plane while the rosette is still behind it.
fn frondShift(lo: f32, hi: f32, heading: f32) -> f32 {
    var farZ: f32 = max(lo*heading,hi*heading);
    return -heading*PERIOD_Z*floor(farZ/PERIOD_Z);
}

fn touches(a: vec3f, b: vec3f, center: vec2f) -> bool {
    if (b.z <= 0.0) { return false; }
    var radius: vec2f = vec2f(0.021,0.026);
    var left: vec2f = (center-radius);
    var right: vec2f = (center+radius);
    var lo: vec2f = min(left*a.z,left*b.z);
    var hi: vec2f = max(right*a.z,right*b.z);
    return b.x >= lo.x && b.y >= lo.y && a.x <= hi.x && a.y <= hi.y;
}

// Compress the two hemispheres into equal halves of the atlas.
// The edge bins include directions parallel to the eye plane.
fn frondBin(lo: vec3f, hi: vec3f, center: vec2f, heading: f32) -> bool {
    var z0: f32 = max(0.0,min(lo.z*heading,hi.z*heading));
    var z1: f32 = min(18.5,max(lo.z*heading,hi.z*heading));
    if (z1<z0) { return false; }
    var a: vec2f = center-vec2f(0.01572);
    var b: vec2f = center+vec2f(0.01572);
    var left: vec2f = a/max(vec2f(0.000001),vec2f(1.0)-abs(a));
    var right: vec2f = b/max(vec2f(0.000001),vec2f(1.0)-abs(b));
    var low: vec2f = min(left*z0,left*z1)-step(vec2f(1.0),-a)*10000.0;
    var high: vec2f = max(right*z0,right*z1)+step(vec2f(1.0),b)*10000.0;
    return hi.x>=low.x && hi.y>=low.y && lo.x<=high.x && lo.y<=high.y;
}

// Additional pages use one word per rosette. Bound both ends of
// the entire drooping frond, including its wind excursion.
fn blades(pixel: vec2f) -> vec4f {
    var page: i32 = i32(pixel.y)/64-1;
    var slope: vec2f = (pixel-vec2f(64.0,32.0+64.0*f32(page+1)))*vec2f(0.04,0.05);
    var eye: vec3f = camera();
    var moving: bool = timberView()>0.0;
    var rear: f32 = step(64.0,pixel.x);
    var heading: f32 = 1.0-2.0*rear;
    var center: vec2f = (pixel-vec2f(32.0+64.0*rear,32.0+64.0*f32(page+1)))/32.0;
    var word: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane<4; lane++) {
        var g: i32 = 4*page+lane;
        var lo: vec3f = textureLoad(bowerTex,vec2i(0,g),0).xyz-eye;
        var hi: vec3f = textureLoad(bowerTex,vec2i(1,g),0).xyz-eye;
        var shiftZ: f32 = 0.0;
        if (moving) {
            shiftZ = frondShift(lo.z,hi.z,heading);
            lo.z += shiftZ;
            hi.z += shiftZ;
            // A wide canopy can graze both ends of the visible interval.
            if (min(lo.z*heading,hi.z*heading)+PERIOD_Z<18.5) {
                word[lane] = 32767.0;
                continue;
            }
            if (!frondBin(lo,hi,center,heading)) { continue; }
        } else if (!touches(lo,hi,slope)) { continue; }
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<15; j++) {
            var i: i32 = g*15+j;
            var root: vec4f = textureLoad(frondsTex,vec2i(0,i),0);
            var p: vec3f = root.xyz-eye;
            p.z += shiftZ;
            var u: vec4f = textureLoad(frondsTex,vec2i(1,i),0);
            var v: vec4f = textureLoad(frondsTex,vec2i(2,i),0);
            var w: vec4f = textureLoad(frondsTex,vec2i(3,i),0);
            // In local coordinates the ribbon is a parabola, always
            // above its chord. Project its box along the tile pencil.
            var rise: f32 = w.w*u.w;
            p += w.xyz*rise;
            var r: vec3f = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*rise+vec3f(0.002);
            if (moving) {
                if (frondBin(p-r,p+r,center,heading)) { bits |= 1u << u32(j); }
                continue;
            }
            if (!touches(p-r,p+r,slope)) { continue; }
            var n: vec3f = cross(u.xyz,vec3f(slope,1.0));
            var radius: f32 = abs(dot(n,v.xyz))*v.w+abs(dot(n,w.xyz))*rise;
            radius += dot(abs(n.xy),vec2f(0.021,0.026))*(p.z+r.z)+0.002;
            if (abs(dot(n,p))<=radius) { bits |= 1u << u32(j); }
        }
        word[lane] = f32(bits);
    }
    return word;
}

fn draw(pixel: vec2f) -> vec4f {
    if (pixel.y>=64.0) { return blades(pixel); }
    var slope: vec2f = (pixel-vec2f(64.0,32.0))*vec2f(0.04,0.05);
    var eye: vec3f = camera();
    var moving: bool = timberView()>0.0;
    var rear: f32 = step(64.0,pixel.x);
    var heading: f32 = 1.0-2.0*rear;
    var center: vec2f = (pixel-vec2f(32.0+64.0*rear,32.0))/32.0;
    var closeLo: u32 = 0u;
    var closeHi: u32 = 0u;
    var backLo: u32 = 0u;
    var backHi: u32 = 0u;
    for (var g: i32 = 0; g < 88; g++) {
        var c: vec3f = textureLoad(bowerTex,vec2i(0,g),0).xyz-eye;
        var d: vec3f = textureLoad(bowerTex,vec2i(1,g),0).xyz-eye;
        var visible: bool = false;
        if (moving) {
            var shiftZ: f32 = frondShift(c.z,d.z,heading);
            c.z += shiftZ;
            d.z += shiftZ;
            visible = frondBin(c,d,center,heading);
            if (min(c.z*heading,d.z*heading)+PERIOD_Z<18.5) {
                c.z += PERIOD_Z*heading;
                d.z += PERIOD_Z*heading;
                visible = visible || frondBin(c,d,center,heading);
            }
        } else {
            visible = touches(c,d,slope);
        }
        if (visible) {
            var bit: u32 = 1u << u32(g%22);
            if (g < 22) { closeLo |= bit; }
            else if (g < 44) { closeHi |= bit; }
            else if (g < 66) { backLo |= bit; }
            else { backHi |= bit; }
        }
    }
    return vec4f(f32(closeLo),f32(closeHi),f32(backLo),f32(backHi));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
