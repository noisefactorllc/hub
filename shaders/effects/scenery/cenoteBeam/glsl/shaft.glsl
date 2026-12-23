#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float drift;
uniform float altitude;
uniform float sunbeam;
uniform float clarity;
uniform float caustics;
uniform float ripples;
uniform float foliage;
uniform float mist;
uniform sampler2D dayTex;
out vec4 fragColor;

// Four corners of the beam irradiance per texel. Evaluate canopy
// transmittance once here for the direct and reflected sightlines.
float beamAt(ivec2 ij) {
    vec2 q = (vec2(ij)+vec2(0.5)-vec2(256.0))/46.0+vec2(0.391,3.271);
    vec2 v = (q-vec2(0.41,3.11))*vec2(0.47,0.417);
    float across = q.x - 0.13*q.y;
    float shafts = 0.21+0.89*exp(-28.7*(across-0.071)*(across-0.071));
    shafts += 0.81*exp(-59.1*(across+0.484)*(across+0.484));
    shafts += 0.69*exp(-37.1*(across-0.791)*(across-0.791));
    return texelFetch(dayTex,ij,0).w*exp(-dot(v,v))*shafts;
}
vec4 draw(vec2 pixel) {
    ivec2 p = ivec2(pixel);
    return vec4(beamAt(p),beamAt(p+ivec2(1,0)),beamAt(p+ivec2(0,1)),beamAt(p+ivec2(1)));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
