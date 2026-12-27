#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float surge;
uniform float altitude;
uniform float sunrays;
uniform float kelpGlow;
uniform float clarity;
uniform float school;
uniform float plankton;
uniform sampler2D rootsTex;
out vec4 fragColor;

const float PI = 3.14159265359;
const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
const float SURF_Y = 9.4;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }
float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    return mix(
        mix(hash21(ivec2(i)), hash21(ivec2(i + vec2(1.0, 0.0))), u.x),
        mix(hash21(ivec2(i + vec2(0.0, 1.0))), hash21(ivec2(i + vec2(1.0, 1.0))), u.x),
        u.y
    );
}

// Seamless integer-periodic Y noise
float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(ivec2(vec2(i.x, y0))), hash21(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hash21(ivec2(vec2(i.x, y1))), hash21(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

float phase() { return TAU*fract(time); }
float shiftZ() { return PERIOD_Z*fract(travel); }
float reefCenterX(float z) {
    float a = z*0.2617993878;
    return 0.67*sin(a)-0.391*cos(2.0*a+0.5)+0.11*sin(3.0*a);
}
// Successive sockets share an endpoint. Each blade stores its own
// horizontal axis, rise, curvature, roll and transverse half width.
vec3 socket(vec4 root, vec4 seed, float f, float side, float size) {
    float t = phase();
    float a = t+5.13*seed.w+3.19*f;
    float b = 2.0*t+4.71*f+TAU*seed.x;
    vec2 swell = vec2(0.97*sin(a)+0.37*cos(b),0.73*cos(a)-0.271*sin(b));
    vec2 bias = vec2(-side*(0.211+0.291*seed.z)*f,0.31*(seed.y-0.51));
    vec2 flow = size*f*(bias+(0.27+0.47*surge)*swell);
    float y = mix(root.y,root.w,f);
    float x = 17.31*f+TAU*seed.z+t;
    vec2 twist = vec2(cos(x),sin(x))*0.151*size*smoothstep(0.0,0.093,f);
    return vec3(root.x+flow.x+twist.x,y,root.z+flow.y+twist.y);
}
vec4 draw(vec2 pixel) {
    int index = int(pixel.x);
    int id = index/48;
    float f = float(index%48);
    float span = 48.0;
    float size = 1.0;
    if (index>=1920) {
        id = 40+(index-1920)/24;
        f = float(index%24);
        span = 24.0;
        size = 0.573;
    }
    vec4 root = texelFetch(rootsTex,ivec2(id,0),0);
    vec4 seed = texelFetch(rootsTex,ivec2(id,1),0);
    float t = phase();
    float h = f/span;
    if (span==48.0) {
        float branchId = floor(f/24.0);
        f -= 24.0*branchId;
        span = 24.0;
        h = f/span;
        seed = fract(seed+branchId*vec4(0.33,0.211,0.63,0.71));
        root.w -= branchId*(0.41+1.151*seed.w);
    }
    float signX = float(id%2)*2.0-1.0;
    float a = hash21(ivec2(vec2(float(index),317.0)));
    float b = hash21(ivec2(vec2(float(index),531.0)));
    float c = hash21(ivec2(vec2(float(index),791.0)));
    float d = hash21(ivec2(vec2(float(index),913.0)));
    float gl = size*(0.61+0.39*smoothstep(0.0,0.21,h));
    float flick = 0.31*sin(t+TAU*seed.z+f*0.291)+0.17*cos(2.0*t+0.731*f);
    float angle = 2.3999632*f+seed.w*13.17+1.31*a+flick;
    if (pixel.y<1.0) {
        return vec4(socket(root,seed,h,signX,size),gl);
    }
    if (pixel.y<2.0) {
        return vec4(socket(root,seed,min(f+1.0,span-1.0)/span,signX,size),root.z);
    }
    if (pixel.y<3.0) {
        float lengthX = (0.43+0.543*b+0.211*h+0.217*flick)*gl;
        float roll = (0.391+0.67*d)*sin(angle+t+0.27*f);
        return vec4(cos(angle),sin(angle),lengthX,roll);
    }
    float lift = gl*(0.371+0.731*c+0.231*flick);
    float sag = gl*(0.71+0.831*b+0.17*d+0.239*flick);
    float wide = gl*(0.201+0.213*c);
    if (index>=1920) { wide *= 1.051; }
    return vec4(lift,sag,wide,a);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
