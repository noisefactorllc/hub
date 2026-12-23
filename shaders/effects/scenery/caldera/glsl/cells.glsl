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
uniform float eruption;
uniform float wind;
uniform float charge;
uniform float river;
uniform float shimmer;
uniform float embers;
out vec4 fragColor;

// A logarithmic procession of expanding thermals. Store the centre and
// orientation of each billow once before evaluating the density volume.
vec4 draw(vec2 pixel) {
    float k = floor(pixel.x)-8.0;
    float angle = 2.09439510239*k;
    float phase = 6.28318530718*fract(time);
    float s = 0.159*exp((k+3.0*fract(time))/5.63);
    float y = s-0.159;
    float width = 0.061+0.197*smoothstep(0.009,0.203,y)+0.107*smoothstep(0.146,0.587,y);
    if (pixel.y<1.0) { return vec4(0.144*width*cos(angle),y,0.113*width*sin(angle),1.0/width); }
    float theta = angle+0.67*sin(phase+7.69*s);
    return vec4(cos(theta),sin(theta),cos(2.0*theta-phase),sin(2.0*theta-phase));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
