#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float blossom;
uniform float sunbeams;
uniform float breeze;
uniform float moss;
uniform float petals;
uniform float drift;
uniform float warmth;
uniform sampler2D sprigsTex;
uniform sampler2D latticeTex;
out vec4 fragColor;

float clockPhase() { return 6.28318530718*fract(time); }

// Only integral row names come through here. Division followed by
// fract can round a row down by one after the walk wraps.

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
float vineView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

float walk() {
    if (!rigChanged()) { return 24.0*fract(travel); }
    float advance = rigOrigin(vec3(0.0),vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5).z;
    return 24.0*fract(travel+advance/24.0);
}

float bendX(float z) {
    float a = z*0.2617993878;
    return 1.117*sin(a)-0.351*cos(2.0*a+0.45);
}

vec3 shotOrigin() {
    float t = clockPhase();
    return vec3(bendX(walk())+0.72*(drift-0.5)+0.055*sin(t),1.48+0.032*cos(2.0*t),0.0);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    float spine = bendX(walk());
    float lateral = eye.x-spine;
    float reach = 0.82+0.77*smoothstep(4.0,5.9,eye.y);
    float edge = max(0.0,abs(lateral)-0.62);
    eye.x = spine+sign(lateral)*(min(0.62,abs(lateral))+edge*reach/(reach+edge));
    eye.y = clamp(eye.y+1.18*smoothstep(2.31,3.89,eye.y),0.4,10.0);
    eye.z = 0.0;
    return eye;
}


// The side sectors receive Z as a slope. Fold its interval into the
// nearest periodic garden. Axial sectors can straddle two whole bays.
bool overlapsBay(vec3 p, vec3 r, int face, float heading, vec2 lo, vec2 hi) {
    if (face==0) {
        float z = p.z*heading;
        if (z+r.z<0.0) { z+=24.0; }
        if (z+r.z>=24.0) { z-=24.0; }
        for (int j = 0; j<2; j++) {
            float nearT = max(0.0,z-r.z);
            float farT = min(24.0,z+r.z);
            vec2 low = min(lo*nearT,lo*farT);
            vec2 high = max(hi*nearT,hi*farT);
            if (p.x+r.x>=low.x && p.y+r.y>=low.y && p.x-r.x<=high.x && p.y-r.y<=high.y) { return true; }
            if (z>r.z) { break; }
            z+=24.0;
        }
        return false;
    }
    vec3 q = p.yzx;
    vec3 radius = r.yzx;
    if (face==2) { q=p.zxy; radius=r.zxy; }
    float nearT = max(0.0,heading*q.z-radius.z);
    float farT = heading*q.z+radius.z;
    if (farT<=0.0) { return false; }
    vec2 low = min(lo*nearT,lo*farT)-radius.xy;
    vec2 high = max(hi*nearT,hi*farT)+radius.xy;
    float shiftZ = 24.0*floor((0.5*(low.y+high.y)-q.y)/24.0+0.5);
    if (face==1) {
        return q.x>=low.x && q.x<=high.x && q.y+shiftZ>=low.y && q.y+shiftZ<=high.y;
    }
    shiftZ=24.0*floor((0.5*(low.x+high.x)-q.x)/24.0+0.5);
    return q.y>=low.y && q.y<=high.y && q.x+shiftZ>=low.x && q.x+shiftZ<=high.x;
}

// Four exact 24-bit candidate sets per tile, two garden rows per
// texel. Open the outer tile edges for extra-wide and portrait lenses.
vec4 draw(vec2 pixel) {
    int layer = int(pixel.y)/48;
    vec2 tile = vec2(floor(pixel.x)-40.0,floor(pixel.y)-float(48*layer)-24.0);
    vec2 lo = tile*vec2(0.0625,0.0625)-vec2(0.0003);
    vec2 hi = lo+vec2(0.0631,0.0631);
    if (tile.x<=-40.0) { lo.x=-256.0; }
    if (tile.x>=39.0) { hi.x=256.0; }
    if (tile.y<=-24.0) { lo.y=-256.0; }
    if (tile.y>=23.0) { hi.y=256.0; }

    bool signedTiles = vineView()>0.0;
    int face = int(pixel.x)/26;
    float heading = 1.0;
    if (signedTiles) {
        if (face>2) { return vec4(0.0); }
        vec2 cell = floor(pixel)-vec2(float(face*26),float(layer*48));
        if (cell.y>=24.0) { cell.y-=24.0; heading=-1.0; }
        lo=cell/vec2(13.0,12.0)-vec2(1.0003);
        hi=lo+vec2(1.0/13.0,1.0/12.0)+vec2(0.0006);
    }
    vec3 eye = camera();
    uint a = 0u;
    uint b = 0u;
    uint c = 0u;
    uint d = 0u;
    for (int j = 0; j<96; j++) {
        vec3 mid = vec3(0.0);
        vec3 rad = vec3(0.0);
        if (layer<24) {
            int id = layer*96+j;
            vec4 p = texelFetch(sprigsTex,ivec2(0,id),0);
            vec4 q = texelFetch(sprigsTex,ivec2(1,id),0);
            mid = p.xyz+vec3(0.0,0.5*q.y,0.0);
            float tie = texelFetch(sprigsTex,ivec2(2,id),0).z;
            mid += vec3(0.5*tie,0.0,0.5*tie*q.z);
            float halfW = 0.5*(q.x+abs(tie))+abs(q.w)+0.019;
            rad = vec3(halfW,0.5*abs(q.y),halfW*abs(q.z));
            if (signedTiles) {
                rad.z=0.5*q.x+(abs(q.w)+0.019+0.5*abs(tie))*abs(q.z);
            }

        } else {
            int id = (layer-24)*96+j;
            vec4 piece = texelFetch(latticeTex,ivec2(0,id),0);
            mid = piece.xyz;
            vec4 u = texelFetch(latticeTex,ivec2(1,id),0);
            vec4 v = texelFetch(latticeTex,ivec2(2,id),0);
            vec4 w = texelFetch(latticeTex,ivec2(3,id),0);
            rad = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*w.w;
            if (signedTiles && piece.w==3.0) {
                vec3 bough = vec3(2.31,1.981,2.31)*vineView();
                vec3 low = min(mid-rad,mid+w.xyz*w.w-bough);
                vec3 high = max(mid+rad,mid+w.xyz*w.w+bough);
                mid=0.5*(low+high);
                rad=0.5*(high-low);
            }
        }
        bool member = false;
        if (signedTiles) {
            member=overlapsBay(mid-eye,rad+vec3(0.002),face,heading,lo,hi);
        } else {
            vec3 s = mid-eye-rad-vec3(0.002);
            vec3 t = mid-eye+rad+vec3(0.002);
            if (t.z<=0.0) { continue; }
            vec2 l = lo*max(0.0,s.z);
            vec2 h = hi*max(0.0,s.z);
            vec2 low = min(l,lo*t.z);
            vec2 high = max(h,hi*t.z);
            if (t.x<low.x || t.y<low.y || s.x>high.x || s.y>high.y) { continue; }
            member = true;
        }
        if (!member) { continue; }
        uint bit = 1u << uint(j%24);
        if (j<24) { a |= bit; }
        else if (j<48) { b |= bit; }
        else if (j<72) { c |= bit; }
        else { d |= bit; }
    }
    return vec4(float(a),float(b),float(c),float(d));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
