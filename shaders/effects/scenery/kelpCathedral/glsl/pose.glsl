#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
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
// Each school turns as a unit while its members swim at different
// phases. Store an actual heading so a fish can bank across the eye.
vec4 draw(vec2 pixel) {
    float i = floor(pixel.x);
    float a = hash21(ivec2(vec2(i,91.0)));
    float b = hash21(ivec2(vec2(i,199.0)));
    float c = hash21(ivec2(vec2(i,109.0)));
    float d = hash21(ivec2(vec2(i,43.0)));
    float t = phase();
    float band = floor(i/48.0);
    float signX = 1.0-2.0*band;
    float turn = signX*t+3.17*band+0.43+3.917*(a-0.5);
    float x = 2.83*sin(turn)+1.31*(c-0.5);
    float y = 2.53+0.57*band+0.53*sin(turn+2.61)+1.17*(b-0.5)+0.21*cos(t*2.0+TAU*c);
    float z = 6.93+1.313*band-1.91*cos(turn)+2.31*(d-0.5);
    if (pixel.y<1.0) {
        float lengthX = (0.119+0.129*hash21(ivec2(vec2(i,177.0))))*(0.77+0.33*school);
        return vec4(x,y,z,lengthX);
    }
    vec3 heading = vec3(2.83*cos(turn),0.53*cos(turn+2.61),1.91*sin(turn))*signX;
    heading.y -= 0.42*sin(t*2.0+TAU*c);
    return vec4(normalize(heading),sin(15.0*t+31.73*i));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
