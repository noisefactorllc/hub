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
    wind: f32,
    runnel: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var boundsTex: texture_2d<f32>;
@group(0) @binding(2) var bowerTex: texture_2d<f32>;
@group(0) @binding(3) var poseTex: texture_2d<f32>;
@group(0) @binding(4) var frondsTex: texture_2d<f32>;

@group(0) @binding(5) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(6) var<uniform> viewTanHalfFov: f32;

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

fn rainView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    return vec3f(0.791*(uniforms.travel-0.5),0.839+0.37*(uniforms.altitude-0.5),1.37*(uniforms.approach-0.5));
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    // Follow the valley bend as the dolly passes the lower buttresses.
    var bend: f32 = smoothstep(2.08,4.79,-eye.z)*(1.0-smoothstep(7.43,11.12,-eye.z));
    eye.x -= 1.67*bend;
    var z: f32 = clamp(eye.z,-2.1,11.6);
    var center: f32 = 0.18*z+0.032*z*z/(1.0+0.054*z)+0.37*sin(z*0.91-0.6)-0.38;
    var rise: f32 = smoothstep(0.38,2.18,abs(eye.x-center));
    var outer: f32 = max(1.0-smoothstep(-1.04,-0.66,eye.z),smoothstep(10.3,11.6,eye.z));
    var floorY: f32 = 0.44+0.90*max(outer,rise);
    eye.y = max(eye.y,mix(min(floorY,shotOrigin().y),floorY,rainView()));
    return eye;
}

// Cull entire families in slope space. The pencil through a tile is bounded
// by its slopes at both depth endpoints. Keep partially overlapping cells.
fn touches(a: vec3f, b: vec3f, center: vec2f) -> bool {
    if (b.z <= 0.0) { return false; }
    var radius: vec2f = vec2f(0.021,0.026);
    var left: vec2f = (center-radius);
    var right: vec2f = (center+radius);
    var lo: vec2f = min(left*a.z,left*b.z);
    var hi: vec2f = max(right*a.z,right*b.z);
    return b.x >= lo.x && b.y >= lo.y && a.x <= hi.x && a.y <= hi.y;
}

// This part of the atlas holds individual members within the visible
// families. Keep all leaves, including both ends of the curved blade.
fn members(pixel: vec2f) -> vec4f {
    var page: i32 = (i32(pixel.y)/64)-1;
    var slope: vec2f = (vec2f(pixel.x,pixel.y-f32(page+1)*64.0)-vec2f(64.0,32.0))*vec2f(0.04,0.05);
    var eye: vec3f = camera();
    var leaf: bool = page>=5;
    var count: i32 = 12;
    if (leaf) { count = 9; page -= 5; }
    var word: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane<4; lane++) {
        var bits: u32 = 0u;
        for (var part: i32 = 0; part<2; part++) {
            var g: i32 = page*8+2*lane+part;
            if (g>=35) { break; }
            var a: vec3f = vec3f(0.0);
            var b: vec3f = vec3f(0.0);
            if (leaf) {
                a = textureLoad(bowerTex,vec2i(0,g),0).xyz-eye;
                b = textureLoad(bowerTex,vec2i(1,g),0).xyz-eye;
            } else {
                a = textureLoad(boundsTex,vec2i(0,g),0).xyz-eye;
                b = textureLoad(boundsTex,vec2i(1,g),0).xyz-eye;
            }
            if (!touches(a,b,slope)) { continue; }
            for (var k: i32 = 0; k<count; k++) {
                var i: i32 = g*count+k;
                var p: vec3f = vec3f(0.0);
                var u: vec4f = vec4f(0.0);
                var v: vec4f = vec4f(0.0);
                var w: vec4f = vec4f(0.0);
                if (leaf) {
                    p = textureLoad(frondsTex,vec2i(0,i),0).xyz-eye;
                    u = textureLoad(frondsTex,vec2i(1,i),0);
                    v = textureLoad(frondsTex,vec2i(2,i),0);
                    w = textureLoad(frondsTex,vec2i(3,i),0);
                } else {
                    p = textureLoad(poseTex,vec2i(0,i),0).xyz-eye;
                    u = textureLoad(poseTex,vec2i(1,i),0);
                    v = textureLoad(poseTex,vec2i(2,i),0);
                    w = textureLoad(poseTex,vec2i(3,i),0);
                }
                var extent: vec3f = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*w.w+vec3f(0.002);
                if (touches(p-extent,p+extent,slope)) { bits = bits | (1u << u32(k+part*count)); }
            }
        }
        word[lane] = f32(bits);
    }
    return word;
}
// Compress slopes separately on both hemispheres. Extreme cells
// include the equator, where the ray can be parallel to the creek.
fn fernBins(pixel: vec2f) -> vec4f {
    var eye: vec3f = camera();
    var rear: f32 = step(64.0,pixel.x);
    var center: vec2f = (pixel-vec2f(32.0+64.0*rear,672.0))/32.0;
    var low: vec2f = center-vec2f(0.01572);
    var high: vec2f = center+vec2f(0.01572);
    var sl: vec2f = low/max(vec2f(0.000001),vec2f(1.0)-abs(low));
    var sh: vec2f = high/max(vec2f(0.000001),vec2f(1.0)-abs(high));
    var masks: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane<4; lane++) {
        var word: u32 = 0u;
        for (var k: i32 = 0; k<16; k++) {
            var g: i32 = lane*16+k;
            var lo: vec3f = textureLoad(bowerTex,vec2i(0,g),0).xyz-eye;
            var hi: vec3f = textureLoad(bowerTex,vec2i(1,g),0).xyz-eye;
            var z0: f32 = mix(lo.z,-hi.z,rear);
            var z1: f32 = mix(hi.z,-lo.z,rear);
            if (z1<0.0) { continue; }
            z0 = max(0.0,z0);
            var left: vec2f = min(sl*z0,sl*z1)-step(vec2f(1.0),-low)*10000.0;
            var right: vec2f = max(sh*z0,sh*z1)+step(vec2f(1.0),high)*10000.0;
            if (hi.x>=left.x && hi.y>=left.y && lo.x<=right.x && lo.y<=right.y) {
                word = word | (1u << u32(k));
            }
        }
        masks[lane] = f32(word);
    }
    return masks;
}

fn draw(pixel: vec2f) -> vec4f {
    if (pixel.y>=640.0) { return fernBins(pixel); }
    if (pixel.y>=64.0) { return members(pixel); }
    var slope: vec2f = (pixel-vec2f(64.0,32.0))*vec2f(0.04,0.05);
    var eye: vec3f = camera();
    var woodLo: u32 = 0u;
    var woodHi: u32 = 0u;
    var leafLo: u32 = 0u;
    var leafHi: u32 = 0u;
    for (var g: i32 = 0; g < 35; g++) {
        var a: vec3f = textureLoad(boundsTex,vec2i(0,g),0).xyz-eye;
        var b: vec3f = textureLoad(boundsTex,vec2i(1,g),0).xyz-eye;
        if (touches(a,b,slope)) {
            if (g < 18) { woodLo |= (1u << u32(g)); }
            else { woodHi |= (1u << u32(g-18)); }
        }
        if (g < 32) {
            var c: vec3f = textureLoad(bowerTex,vec2i(0,g),0).xyz-eye;
            var d: vec3f = textureLoad(bowerTex,vec2i(1,g),0).xyz-eye;
            if (touches(c,d,slope)) {
                if (g < 16) { leafLo |= (1u << u32(g)); }
                else { leafHi |= (1u << u32(g-16)); }
            }
        }
    }
    return vec4f(f32(woodLo),f32(woodHi),f32(leafLo),f32(leafHi));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
