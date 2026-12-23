#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float aurora;
uniform float biolum;
uniform float snow;
uniform float ripples;
uniform float stars;
uniform sampler2D profileTex;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

ivec2 cell(vec2 p) { return ivec2(floor(p*vec2(71.0,83.0)+vec2(4.0,3.0))); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

float axisX(float z) {
    float a = TAU*z/24.0;
    return 0.49*sin(a-0.74)-0.24*cos(2.0*a+0.29);
}
vec3 kayak() {
    float z = PERIOD_Z*fract(travel);
    float t = TAU*fract(time);
    return vec3(0.57*axisX(z)+1.44*(drift-0.5)+0.12*sin(t),1.584+0.61*(altitude-0.5)+0.041*cos(2.0*t),z);
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    return mix(mix(hash21(cell(i)), hash21(cell(i + vec2(1.0, 0.0))), u.x),
               mix(hash21(cell(i + vec2(0.0, 1.0))), hash21(cell(i + vec2(1.0, 1.0))), u.x), u.y);
}

// At a given bearing, every sky ray crosses the same set of folds.
// Cache their elevations and emission once per bearing. The last row
// bounds the mountains in the same coordinates as the eye pass.
vec4 draw(vec2 pixel) {
    int ix = int(pixel.x);
    int row = int(pixel.y);
    if (row==28) {
        float eye = kayak().y;
        float slope = -1.0;
        for (int j = 0; j<48; j++) {
            vec4 h = texelFetch(profileTex,ivec2(ix,j),0)-vec4(eye);
            vec4 dist = vec4(28.0,28.5,29.0,29.5)+vec4(float(j)*2.0);
            vec4 grade = h/dist;
            slope = max(slope,max(max(grade.x,grade.y),max(grade.z,grade.w)));
        }
        return vec4(slope+0.00001,0.0,0.0,0.0);
    }
    float a = (pixel.x/992.0-0.5)*1.92;
    float t = TAU*fract(time);
    float z = float(row)/27.0;
    float u = a+0.058*sin(2.0*t+0.84)+0.037*(1.0-z);
    float w = u-0.053*z+0.041*sin(z*6.27+t)+0.029*cos(t);
    float kink = 0.086*tanh(clamp(29.8*(w-0.027),-6.0,6.0))+0.118*w;
    float h = 0.317+kink+0.014*sin(w*27.0+t)+0.019*sin(t+1.74*z);
    w += 0.009*sin(43.0*w+1.68*z+t)+0.016*sin(w*21.12-t);
    float fine = noise2(vec2(w*236.0+1.0*sin(t),0.72*cos(t)+4.93));
    float ribs = noise2(vec2(w*73.1+0.86*sin(t),4.31+0.38*cos(t)));
    float amplitude = 0.33+0.543*fine+0.693*ribs;
    return vec4(h+(z-0.5)*0.45,amplitude,u+0.186-0.047*sin(t+3.22*z),ribs);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
