#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float azure;
uniform float dunes;
uniform float breach;
uniform float lift;
uniform float gilt;
uniform float sunburst;
uniform float spindrift;
uniform float focus;
uniform sampler2D poseTex;
uniform sampler2D boundsTex;
out vec4 fragColor;

float lap() { return 6.28318530718*fract(time); }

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

float chinaView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    float t = lap();
    float sway = 0.67*sin(2.0*t)+0.12*sin(5.0*t);
    return vec3(sway+1.358*(approach-0.5),1.306+1.06*(altitude-0.5)+0.085*sin(3.0*t),0.0);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),4.0);
    // Clear the salt envelope along the track and over the high lateral banks.
    float route = 0.09817477*(eye.z+64.0*fract(travel));
    float trail = 2.83*sin(3.0*route+0.51)+0.811*cos(5.0*route+0.31);
    float bound = 0.71+(0.37+0.73*dunes)*0.558*smoothstep(0.39,4.73,abs(eye.x-trail)+0.17);
    bound += (0.36+1.23*dunes)*1.784*smoothstep(2.21,10.91,abs(eye.x)+2.0);
    eye.y = max(eye.y,mix(min(bound,shotOrigin().y),bound,chinaView()));
    return eye;
}

vec3 daylight() {
    return normalize(vec3(0.817+0.134*sin(lap()),0.553+0.023*cos(lap()),1.0));
}

// Clip the full box of each chip to both the eye's frustum and the
// sun's orthographic grid. Pack complete membership in exact float words.
bool overlaps(vec3 a, vec3 b, vec2 lo, vec2 hi, vec3 axis, bool light) {
    if (light) {
        vec2 first = a.xz-b.y*axis.xz;
        vec2 last = b.xz-a.y*axis.xz;
        return first.x<=hi.x && first.y<=hi.y && last.x>=lo.x && last.y>=lo.y;
    }
    float nearZ = max(0.0,max(a.z,-b.z));
    float farZ = max(b.z,-a.z);
    vec2 start = lo*nearZ;
    vec2 stop = lo*farZ;
    vec2 x = b.xy*(vec2(1.0)-abs(lo))-min(start,stop);
    vec2 y = max(hi*nearZ,hi*farZ)-a.xy*(vec2(1.0)-abs(hi));
    return min(min(x.x,x.y),min(y.x,y.y))>= -0.00091;
}
vec4 draw(vec2 pixel) {
    ivec2 address = ivec2(floor(pixel));
    bool light = address.y>=64;
    bool periodic = chinaView()>0.0;
    float copyZ = 0.0;
    if (address.x>=320) {
        if (!periodic) { return vec4(0.0); }
        copyZ = 64.0;
    }
    vec2 tile = vec2(float(address.x%80),float(address.y%64));
    vec2 lo = tile/vec2(40.0,32.0)-vec2(1.0);
    vec2 hi = lo+vec2(1.0/40.0,1.0/32.0);
    vec3 axis = daylight();
    axis = axis/axis.y;
    vec3 eye = camera();
    if (light) {
        eye = vec3(0.0,0.0,eye.z);
        lo = tile-vec2(40.0,13.0);
        if (periodic) { lo.y -= 19.0; }
        hi = lo+vec2(1.0);
        if (address.x%80==0) { lo.x = -1000.0; }
        if (address.x%80==79) { hi.x = 1000.0; }
        if (address.y==64) { lo.y = -1000.0; }
        if (address.y==127) { hi.y = 1000.0; }
    }
    vec4 words = vec4(0.0);
    int startGroup = ((address.x%320)/80)*8;
    for (int lane = 0; lane<4; lane++) {
        uint bits = 0u;
        for (int halfWord = 0; halfWord<2; halfWord++) {
            int g = startGroup+2*lane+halfWord;
            if (g>=31) { break; }
            vec3 a = texelFetch(boundsTex,ivec2(0,g),0).xyz-eye;
            vec3 b = texelFetch(boundsTex,ivec2(1,g),0).xyz-eye;
            // When a cluster spans a wrap boundary its members can occupy
            // either period. Test the translated bounds of both fragments.
            bool found = false;
            if (periodic) {
                float frontShift = 64.0*floor((a.z+4.0)/64.0)+copyZ;
                float backShift = 64.0*floor((b.z+4.0)/64.0)+copyZ;
                if (backShift!=frontShift) {
                    vec3 delta = vec3(0.0,0.0,backShift);
                    found = backShift-frontShift>64.0 || overlaps(a-delta,b-delta,lo,hi,axis,light);
                }
                a.z -= frontShift;
                b.z -= frontShift;
            }
            if (!found && !overlaps(a,b,lo,hi,axis,light)) { continue; }
            for (int j = 0; j<12; j++) {
                int i = g*12+j;
                vec3 p = texelFetch(poseTex,ivec2(0,i),0).xyz-eye;
                vec4 u = texelFetch(poseTex,ivec2(1,i),0);
                vec4 v = texelFetch(poseTex,ivec2(2,i),0);
                vec4 w = texelFetch(poseTex,ivec2(3,i),0);
                vec3 extent = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*w.w+vec3(0.002);
                if (periodic) {
                    p.z -= 64.0*floor((p.z+4.0)/64.0)+copyZ;
                    if (abs(p.z)>53.01+extent.z) { continue; }
                }
                if (overlaps(p-extent,p+extent,lo,hi,axis,light)) { bits = bits | (1u<<uint(12*halfWord+j)); }
            }
        }
        words[lane] = float(bits);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
