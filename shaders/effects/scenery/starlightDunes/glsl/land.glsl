#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float milkyway;
uniform float stars;
uniform float airglow;
uniform float ripples;
uniform float moonlight;
out vec4 fragColor;

const float TAU = 6.28318530718;

float sq(float v) { return v*v; }
float wrapMod(float x, float m) { return x-m*floor(x/m); }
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

float crest(float z) {
    float a = z*(TAU/32.0);
    return -1.743*sin(2.0*a+0.107)-0.471*cos(a-0.21)-0.39*sin(3.0*a+0.257);
}

float knifeProfileClean(float d, float wLeft, float wRight) {
    float isRight = step(0.0, d);
    float s = mix(-d / wLeft, d / wRight, isRight);
    float sSmooth = sqrt(s * s + 0.0025) - 0.05;
    return exp(-sSmooth * sSmooth * 0.44 - sSmooth * 0.64);
}

// Extend each face through the crest at the opposing slope. The lower
// envelope is continuous even where the wind has left a sharp lip.
vec4 draw(vec2 pixel) {
    float x = (pixel.x-256.0)*0.125;
    float z = pixel.y/12.0;
    float a = z*(TAU/32.0);
    float center = crest(z);
    float d = x-center;
    float rise = 2.671-0.637*cos(a-0.239)+0.169*cos(2.0*a+0.391);
    float angle = mix(0.371,0.711,step(0.0,d));
    float h = rise*exp(-abs(d)*angle/rise-0.019*sq(d));
    float land = 0.197*sin(a+0.21*x)+0.157*cos(2.0*a-0.083*x);
    float scatter = noise2Z(vec2(x*0.39,z*0.21875),7.0);
    float side = 2.0*step(0.0,d)-1.0;
    float wx = 0.471*cos(a-0.39*x)+0.239*sin(3.0*a-0.37*x);
    float erg = 0.0;
    for (int j = 0; j<4; j++) {
        float f = float(j);
        float k = f*6.819+1.417*side;
        float ridge = side*(8.713+6.237*f+1.847*sin(a+k)+1.337*cos(2.0*a-1.317*k)+0.611*sin(3.0*a-0.71*k));
        float amp = 1.37+0.61*sin(a+2.7*k)+0.51*cos(2.0*a+1.69*k);
        float offset = x+wx-ridge;
        float chain = amp*knifeProfileClean(offset,3.53,1.47);
        float spur = (0.71+0.53*scatter)*knifeProfileClean(offset+2.9*sin(2.0*a+k),2.79,1.19);
        erg = max(erg,max(chain,spur));
    }
    float flank = smoothstep(1.37,5.31,abs(d));
    float pad = 0.074+0.23*flank;
    float saddle = max(0.0,pad-abs(h-erg));
    h = max(h,erg)+0.25*saddle*saddle/pad;
    h += land+(0.058+0.41*flank)*(scatter-0.5)+0.141*flank*wx;
    float face = h+1.103*max(d,0.0);
    float lee = h-1.103*min(d,0.0);
    return vec4(face,lee,d,scatter);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
