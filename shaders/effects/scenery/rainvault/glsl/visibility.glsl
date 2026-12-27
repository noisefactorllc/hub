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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float wind;
uniform float runnel;
uniform sampler2D boundsTex;
uniform sampler2D bowerTex;
uniform sampler2D poseTex;
uniform sampler2D frondsTex;
out vec4 fragColor;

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

float rainView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

vec3 shotOrigin() {
    return vec3(0.791*(travel-0.5),0.839+0.37*(altitude-0.5),1.37*(approach-0.5));
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),1.5);
    // Follow the valley bend as the dolly passes the lower buttresses.
    float bend = smoothstep(2.08,4.79,-eye.z)*(1.0-smoothstep(7.43,11.12,-eye.z));
    eye.x -= 1.67*bend;
    float z = clamp(eye.z,-2.1,11.6);
    float center = 0.18*z+0.032*z*z/(1.0+0.054*z)+0.37*sin(z*0.91-0.6)-0.38;
    float rise = smoothstep(0.38,2.18,abs(eye.x-center));
    float outer = max(1.0-smoothstep(-1.04,-0.66,eye.z),smoothstep(10.3,11.6,eye.z));
    float floorY = 0.44+0.90*max(outer,rise);
    eye.y = max(eye.y,mix(min(floorY,shotOrigin().y),floorY,rainView()));
    return eye;
}

// Cull entire families in slope space. The pencil through a tile is bounded
// by its slopes at both depth endpoints. Keep partially overlapping cells.
bool touches(vec3 a, vec3 b, vec2 center) {
    if (b.z <= 0.0) { return false; }
    vec2 radius = vec2(0.021,0.026);
    vec2 left = (center-radius);
    vec2 right = (center+radius);
    vec2 lo = min(left*a.z,left*b.z);
    vec2 hi = max(right*a.z,right*b.z);
    return b.x >= lo.x && b.y >= lo.y && a.x <= hi.x && a.y <= hi.y;
}

// This part of the atlas holds individual members within the visible
// families. Keep all leaves, including both ends of the curved blade.
vec4 members(vec2 pixel) {
    int page = (int(pixel.y)/64)-1;
    vec2 slope = (vec2(pixel.x,pixel.y-float(page+1)*64.0)-vec2(64.0,32.0))*vec2(0.04,0.05);
    vec3 eye = camera();
    bool leaf = page>=5;
    int count = 12;
    if (leaf) { count = 9; page -= 5; }
    vec4 word = vec4(0.0);
    for (int lane = 0; lane<4; lane++) {
        uint bits = 0u;
        for (int part = 0; part<2; part++) {
            int g = page*8+2*lane+part;
            if (g>=35) { break; }
            vec3 a = vec3(0.0);
            vec3 b = vec3(0.0);
            if (leaf) {
                a = texelFetch(bowerTex,ivec2(0,g),0).xyz-eye;
                b = texelFetch(bowerTex,ivec2(1,g),0).xyz-eye;
            } else {
                a = texelFetch(boundsTex,ivec2(0,g),0).xyz-eye;
                b = texelFetch(boundsTex,ivec2(1,g),0).xyz-eye;
            }
            if (!touches(a,b,slope)) { continue; }
            for (int k = 0; k<count; k++) {
                int i = g*count+k;
                vec3 p = vec3(0.0);
                vec4 u = vec4(0.0);
                vec4 v = vec4(0.0);
                vec4 w = vec4(0.0);
                if (leaf) {
                    p = texelFetch(frondsTex,ivec2(0,i),0).xyz-eye;
                    u = texelFetch(frondsTex,ivec2(1,i),0);
                    v = texelFetch(frondsTex,ivec2(2,i),0);
                    w = texelFetch(frondsTex,ivec2(3,i),0);
                } else {
                    p = texelFetch(poseTex,ivec2(0,i),0).xyz-eye;
                    u = texelFetch(poseTex,ivec2(1,i),0);
                    v = texelFetch(poseTex,ivec2(2,i),0);
                    w = texelFetch(poseTex,ivec2(3,i),0);
                }
                vec3 extent = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*w.w+vec3(0.002);
                if (touches(p-extent,p+extent,slope)) { bits = bits | (1u << uint(k+part*count)); }
            }
        }
        word[lane] = float(bits);
    }
    return word;
}
// Compress slopes separately on both hemispheres. Extreme cells
// include the equator, where the ray can be parallel to the creek.
vec4 fernBins(vec2 pixel) {
    vec3 eye = camera();
    float rear = step(64.0,pixel.x);
    vec2 center = (pixel-vec2(32.0+64.0*rear,672.0))/32.0;
    vec2 low = center-vec2(0.01572);
    vec2 high = center+vec2(0.01572);
    vec2 sl = low/max(vec2(0.000001),vec2(1.0)-abs(low));
    vec2 sh = high/max(vec2(0.000001),vec2(1.0)-abs(high));
    vec4 masks = vec4(0.0);
    for (int lane = 0; lane<4; lane++) {
        uint word = 0u;
        for (int k = 0; k<16; k++) {
            int g = lane*16+k;
            vec3 lo = texelFetch(bowerTex,ivec2(0,g),0).xyz-eye;
            vec3 hi = texelFetch(bowerTex,ivec2(1,g),0).xyz-eye;
            float z0 = mix(lo.z,-hi.z,rear);
            float z1 = mix(hi.z,-lo.z,rear);
            if (z1<0.0) { continue; }
            z0 = max(0.0,z0);
            vec2 left = min(sl*z0,sl*z1)-step(vec2(1.0),-low)*10000.0;
            vec2 right = max(sh*z0,sh*z1)+step(vec2(1.0),high)*10000.0;
            if (hi.x>=left.x && hi.y>=left.y && lo.x<=right.x && lo.y<=right.y) {
                word = word | (1u << uint(k));
            }
        }
        masks[lane] = float(word);
    }
    return masks;
}

vec4 draw(vec2 pixel) {
    if (pixel.y>=640.0) { return fernBins(pixel); }
    if (pixel.y>=64.0) { return members(pixel); }
    vec2 slope = (pixel-vec2(64.0,32.0))*vec2(0.04,0.05);
    vec3 eye = camera();
    uint woodLo = 0u;
    uint woodHi = 0u;
    uint leafLo = 0u;
    uint leafHi = 0u;
    for (int g = 0; g < 35; g++) {
        vec3 a = texelFetch(boundsTex,ivec2(0,g),0).xyz-eye;
        vec3 b = texelFetch(boundsTex,ivec2(1,g),0).xyz-eye;
        if (touches(a,b,slope)) {
            if (g < 18) { woodLo |= (1u << uint(g)); }
            else { woodHi |= (1u << uint(g-18)); }
        }
        if (g < 32) {
            vec3 c = texelFetch(bowerTex,ivec2(0,g),0).xyz-eye;
            vec3 d = texelFetch(bowerTex,ivec2(1,g),0).xyz-eye;
            if (touches(c,d,slope)) {
                if (g < 16) { leafLo |= (1u << uint(g)); }
                else { leafHi |= (1u << uint(g-16)); }
            }
        }
    }
    return vec4(float(woodLo),float(woodHi),float(leafLo),float(leafHi));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
