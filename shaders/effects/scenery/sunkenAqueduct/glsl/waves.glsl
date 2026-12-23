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
uniform float sunlight;
uniform float ripples;
uniform float mist;
uniform float motes;
uniform float focus;
out vec4 fragColor;

float phase() { return 6.28318531*fract(time); }

// Travel is an integral number of wave periods along the canal.
// Store elevation and its analytic derivatives together.
vec3 wave(vec2 p, vec2 k, float offset, float amp) {
    float a = dot(p,k)+offset;
    return amp*vec3(sin(a),k*cos(a));
}
vec4 draw(vec2 pixel) {
    vec2 p = (floor(pixel)-vec2(128.0,0.0))*vec2(0.0625,0.031640625);
    float t = phase();
    vec3 h = wave(p,vec2(1.731,3.102807559),t,0.0101);
    h += wave(p,vec2(-2.73,5.429913228),-2.0*t,0.0064);
    h += wave(p,vec2(3.173,8.920571732),3.0*t,0.0041);
    h += wave(p,vec2(-5.817,12.023379292),-4.0*t,0.0029);
    h += wave(p,vec2(7.313,18.616845355),5.0*t,0.0021);
    h += wave(p,vec2(-12.62,25.210311418),6.0*t,0.0012);
    h += wave(p,vec2(9.24,32.579479371),-7.0*t,0.00081);
    h += wave(p,vec2(-6.36,42.275752993),8.0*t,0.00064);
    h += wave(p,vec2(21.31,38.009392599),-5.0*t,0.00058);
    return vec4(h*(0.089+0.574*ripples),1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
