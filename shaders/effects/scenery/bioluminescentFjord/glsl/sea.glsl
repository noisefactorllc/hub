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
uniform float aurora;
uniform float biolum;
uniform float snow;
uniform float ripples;
uniform float stars;
out vec4 fragColor;

const float TAU = 6.28318530718;

// Wave packets propagate in opposite directions across the channel.
// Their analytic derivatives give the optical slope at each intersection.
vec3 mode(vec2 q, vec2 count, float phase, float a) {
    vec2 k = count*TAU/24.0;
    float w = dot(q,k)+phase;
    return vec3(sin(w),k*cos(w))*a;
}
vec4 draw(vec2 pixel) {
    vec2 q = (pixel-vec2(256.0,0.0))*vec2(0.046875,0.03125);
    float t = TAU*fract(time);
    vec3 w = mode(q,vec2(-4.0,11.0),2.0*t,0.013);
    w += mode(q,vec2(2.0,19.0),-2.0*t+1.34,0.0076);
    w += mode(q,vec2(7.0,33.0),3.0*t-1.19,0.0046);
    w += mode(q,vec2(-11.0,58.0),-4.0*t+4.36,0.0023);
    w += mode(q,vec2(41.0,69.0),-5.0*t+2.85,0.0013);
    w += mode(q,vec2(-19.0,119.0),7.0*t-0.72,0.0011);
    w += mode(q,vec2(58.0,157.0),-6.0*t+0.51,0.00051);
    w += mode(q,vec2(81.0,205.0),8.0*t,0.00034);
    return vec4(w*(0.155+0.54*ripples),length(w.yz));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
