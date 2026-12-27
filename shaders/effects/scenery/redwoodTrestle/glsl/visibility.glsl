#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float sunbeams;
uniform float mist;
uniform float foliage;
uniform float water;
uniform float warmth;
uniform sampler2D bowerTex;
uniform sampler2D frondsTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sat(float x) { return clamp(x, 0.0, 1.0); }

// Gently meandering coastal redwood ravine creek centerline.
float creekCenterX(float pzLin) {
    float a = pzLin * (TAU / PERIOD_Z);
    return 0.72 * sin(a) - 0.28 * cos(2.0 * a + 0.6);
}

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

float timberView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}


vec3 rigOrigin(vec3 eye, vec3 right, vec3 up, vec3 ahead, float focusDistance) {
    vec3 offset = -viewMatrix[3].xyz;
    vec3 position = vec3(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    vec3 shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

vec3 shotOrigin() {
    float t = TAU*fract(time);
    float zScroll = fract(travel)*PERIOD_Z;
    float swayX = (sat(drift)-0.5)*1.45+0.14*sin(t);
    float altY = 1.27+(sat(altitude)-0.5)*0.75+0.04*cos(2.0*t);
    return vec3(creekCenterX(zScroll)+swayX,altY,zScroll);
}

vec3 camera() {
    vec3 eye = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3(1.0,0.0,0.0),vec3(0.0,1.0,0.0),vec3(0.0,0.0,1.0),2.0);
    float center = creekCenterX(eye.z);
    float lateral = eye.x-center;
    float beyond = max(0.0,abs(lateral)-1.85);
    float crossBank = min(1.85,abs(lateral))+beyond/(1.0+0.23*beyond);
    eye.x = center+sign(lateral)*crossBank;
    float floorY = 0.43+0.47*smoothstep(0.69,2.0,crossBank)+1.9*smoothstep(1.8,4.97,crossBank)+3.5*smoothstep(4.5,7.13,crossBank);
    eye.y = max(eye.y,mix(0.39,floorY,timberView()));
    return eye;
}
// Cull entire families in slope space. The pencil through a tile is bounded
// by its slopes at both depth endpoints. Keep partially overlapping cells.

// Use the first repeat that can reach the ray. The edge of a frond
// may cross the eye plane while the rosette is still behind it.
float frondShift(float lo, float hi, float heading) {
    float farZ = max(lo*heading,hi*heading);
    return -heading*PERIOD_Z*floor(farZ/PERIOD_Z);
}

bool touches(vec3 a, vec3 b, vec2 center) {
    if (b.z <= 0.0) { return false; }
    vec2 radius = vec2(0.021,0.026);
    vec2 left = (center-radius);
    vec2 right = (center+radius);
    vec2 lo = min(left*a.z,left*b.z);
    vec2 hi = max(right*a.z,right*b.z);
    return b.x >= lo.x && b.y >= lo.y && a.x <= hi.x && a.y <= hi.y;
}

// Compress the two hemispheres into equal halves of the atlas.
// The edge bins include directions parallel to the eye plane.
bool frondBin(vec3 lo, vec3 hi, vec2 center, float heading) {
    float z0 = max(0.0,min(lo.z*heading,hi.z*heading));
    float z1 = min(18.5,max(lo.z*heading,hi.z*heading));
    if (z1<z0) { return false; }
    vec2 a = center-vec2(0.01572);
    vec2 b = center+vec2(0.01572);
    vec2 left = a/max(vec2(0.000001),vec2(1.0)-abs(a));
    vec2 right = b/max(vec2(0.000001),vec2(1.0)-abs(b));
    vec2 low = min(left*z0,left*z1)-step(vec2(1.0),-a)*10000.0;
    vec2 high = max(right*z0,right*z1)+step(vec2(1.0),b)*10000.0;
    return hi.x>=low.x && hi.y>=low.y && lo.x<=high.x && lo.y<=high.y;
}

// Additional pages use one word per rosette. Bound both ends of
// the entire drooping frond, including its wind excursion.
vec4 blades(vec2 pixel) {
    int page = int(pixel.y)/64-1;
    vec2 slope = (pixel-vec2(64.0,32.0+64.0*float(page+1)))*vec2(0.04,0.05);
    vec3 eye = camera();
    bool moving = timberView()>0.0;
    float rear = step(64.0,pixel.x);
    float heading = 1.0-2.0*rear;
    vec2 center = (pixel-vec2(32.0+64.0*rear,32.0+64.0*float(page+1)))/32.0;
    vec4 word = vec4(0.0);
    for (int lane = 0; lane<4; lane++) {
        int g = 4*page+lane;
        vec3 lo = texelFetch(bowerTex,ivec2(0,g),0).xyz-eye;
        vec3 hi = texelFetch(bowerTex,ivec2(1,g),0).xyz-eye;
        float shiftZ = 0.0;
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
        uint bits = 0u;
        for (int j = 0; j<15; j++) {
            int i = g*15+j;
            vec4 root = texelFetch(frondsTex,ivec2(0,i),0);
            vec3 p = root.xyz-eye;
            p.z += shiftZ;
            vec4 u = texelFetch(frondsTex,ivec2(1,i),0);
            vec4 v = texelFetch(frondsTex,ivec2(2,i),0);
            vec4 w = texelFetch(frondsTex,ivec2(3,i),0);
            // In local coordinates the ribbon is a parabola, always
            // above its chord. Project its box along the tile pencil.
            float rise = w.w*u.w;
            p += w.xyz*rise;
            vec3 r = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*rise+vec3(0.002);
            if (moving) {
                if (frondBin(p-r,p+r,center,heading)) { bits |= 1u << uint(j); }
                continue;
            }
            if (!touches(p-r,p+r,slope)) { continue; }
            vec3 n = cross(u.xyz,vec3(slope,1.0));
            float radius = abs(dot(n,v.xyz))*v.w+abs(dot(n,w.xyz))*rise;
            radius += dot(abs(n.xy),vec2(0.021,0.026))*(p.z+r.z)+0.002;
            if (abs(dot(n,p))<=radius) { bits |= 1u << uint(j); }
        }
        word[lane] = float(bits);
    }
    return word;
}

vec4 draw(vec2 pixel) {
    if (pixel.y>=64.0) { return blades(pixel); }
    vec2 slope = (pixel-vec2(64.0,32.0))*vec2(0.04,0.05);
    vec3 eye = camera();
    bool moving = timberView()>0.0;
    float rear = step(64.0,pixel.x);
    float heading = 1.0-2.0*rear;
    vec2 center = (pixel-vec2(32.0+64.0*rear,32.0))/32.0;
    uint closeLo = 0u;
    uint closeHi = 0u;
    uint backLo = 0u;
    uint backHi = 0u;
    for (int g = 0; g < 88; g++) {
        vec3 c = texelFetch(bowerTex,ivec2(0,g),0).xyz-eye;
        vec3 d = texelFetch(bowerTex,ivec2(1,g),0).xyz-eye;
        bool visible = false;
        if (moving) {
            float shiftZ = frondShift(c.z,d.z,heading);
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
            uint bit = 1u << uint(g%22);
            if (g < 22) { closeLo |= bit; }
            else if (g < 44) { closeHi |= bit; }
            else if (g < 66) { backLo |= bit; }
            else { backHi |= bit; }
        }
    }
    return vec4(float(closeLo),float(closeHi),float(backLo),float(backHi));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
