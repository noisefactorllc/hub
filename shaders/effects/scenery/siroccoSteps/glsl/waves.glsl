#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float sunlight;
uniform float ripples;
uniform float wind;
uniform float motes;
uniform float focus;
out vec4 fragColor;

// A periodic height field supplies the water intersections, normals
// and projected area of a pencil of rays refracted onto the bed.
vec4 draw(vec2 pixel) {
    float t = 6.28318530718*fract(time);
    vec2 p = pixel/512.0*8.0;
    float h = 0.0;
    vec2 slope = vec2(0.0);
    vec3 curve = vec3(0.0);
    for (int i = 0; i<9; i++) {
        float k = float(i);
        vec2 dir = vec2(2.0,5.0);
        if (i==1) { dir = vec2(-7.0,3.0); }
        if (i==2) { dir = vec2(4.0,-11.0); }
        if (i==3) { dir = vec2(9.0,17.0); }
        if (i==4) { dir = vec2(-13.0,23.0); }
        if (i==5) { dir = vec2(-23.0,-21.0); }
        if (i==6) { dir = vec2(17.0,-41.0); }
        if (i==7) { dir = vec2(35.0,36.0); }
        if (i==8) { dir = vec2(-29.0,61.0); }
        vec2 freq = dir*0.78539816339;
        float amp = (0.571+0.71*ripples)*0.004371/(1.0+0.213*k*k);
        float phase = dot(freq,p)+t*(2.0+floor(0.893*k))+k*1.317;
        float height = sin(phase)*amp;
        h += height;
        slope += freq*(amp*cos(phase));
        curve -= vec3(freq.x*freq.x,freq.x*freq.y,freq.y*freq.y)*height;
    }
    vec3 delta = vec3(1.0,0.0,1.0)+0.607*curve;
    float area = abs(delta.x*delta.z-delta.y*delta.y);
    float net = 0.79*exp(-6.37*area)+0.33*exp(-26.0*area);
    return vec4(h,slope,net);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
