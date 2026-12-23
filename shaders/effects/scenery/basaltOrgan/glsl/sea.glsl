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
uniform float swell;
uniform float sunlight;
uniform float mist;
uniform float motes;
uniform float focus;
out vec4 fragColor;

const float TAU = 6.28318530718;

vec3 swellMode(vec2 p, vec2 k, float h, float phase, float sharp) {
    float a = dot(p,k)+phase;
    float s = sin(a);
    return vec3(s+sharp*(s*s-0.5),cos(a)*(1.0+2.0*sharp*s)*k)*h;
}
// Lock height and optical gradient together. The last modes represent
// reflected waves returning from the jagged intertidal shelf.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(320.0,96.0))/48.0;
    float t = TAU*fract(time);
    vec3 h = swellMode(p,vec2(0.19,1.86),0.071,t,0.19);
    h += swellMode(p,vec2(-0.87,3.08),0.039,2.0*t+0.87,0.17);
    h += swellMode(p,vec2(1.73,4.91),0.026,3.0*t+1.39,0.14);
    h += swellMode(p,vec2(-3.11,6.94),0.013,4.0*t-0.32,0.19);
    h += swellMode(p,vec2(-6.44,-3.78),0.008,3.0*t+0.91,0.19);
    h += swellMode(p,vec2(5.1,11.32),0.007,5.0*t+0.59,0.12);
    h += swellMode(p,vec2(6.6,-13.57),0.005,5.0*t-0.12,0.11);
    h += swellMode(p,vec2(16.13,19.76),0.003,6.0*t+2.33,0.11);
    h += swellMode(p,vec2(12.34,29.37),0.0018,7.0*t+3.61,0.12);
    h += swellMode(p,vec2(-23.23,35.71),0.0011,8.0*t-1.91,0.09);
    h *= 0.31+0.51*swell;
    return vec4(h,length(h.yz));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
