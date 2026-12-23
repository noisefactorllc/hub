#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float swell;
uniform float squall;
uniform float horizonBreak;
uniform float spray;
uniform float basalt;
uniform float drift;
uniform float exposure;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 36.0;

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

float rigFov() {
    return viewTanHalfFov / 0.5773502691896258;
}

// 0 in the original shot, 1 after the first degrees of a turn.
float leaving() {
    return smoothstep(0.0,0.09,length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0))+length(viewMatrix[1].xyz-vec3(0.0,1.0,0.0))
        +0.1*length(viewMatrix[3].xyz+vec3(0.0,0.0,5.0))+abs(rigFov()-1.0));
}
float sq(float x) { return x * x; }
float wrapMod(float x, float m) { return x - m * floor(x / m); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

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

float fbm3Z(vec2 p, float repY) {
    float v = 0.0;
    float a = 0.52;
    vec2 q = p;
    float r = repY;
    for (int i = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

vec4 draw(vec2 pixel) {
    float t = fract(time)*TAU;
    vec2 p = (floor(pixel)-vec2(192.0,0.0))/12.0;
    float z = p.y+fract(travel)*36.0;
    vec2 q = vec2(p.x,z);
    float height = sin(dot(q,vec2(0.43,TAU/9.0))+2.0*t);
    float crest = cos(dot(q,vec2(-0.89,TAU/6.0))+3.0*t+0.391*height);
    float roll = sin(dot(q,vec2(1.01,TAU/3.0))+4.0*t+0.31*crest);
    float fold = 0.57*height+0.31*crest+0.21*roll;
    float noise = fbm3Z(q*vec2(1.37,44.0/36.0)+vec2(0.27*sin(t),0.53*cos(t)),44.0);
    float wave = fold+0.21*sq(fold)+0.53*(noise-0.51);
    float gain = 0.19+0.329*swell;
    float calm = 1.0-smoothstep(24.0,35.0,p.y);
    // The map repeats along the channel. A turned view flattens it by distance.
    if (rigChanged()) { calm = mix(calm,1.0,leaving()); }
    float sea = gain*wave*calm;
    float coast = 1.0-smoothstep(14.51,15.73,abs(p.x));
    return vec4(sea*coast,height,crest,fold);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
