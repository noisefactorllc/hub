#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp sampler2D;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float filaments;
uniform float fluting;
uniform float spread;
uniform float undulation;
uniform float transmission;
uniform float dew;
uniform float veil;
uniform float focus;
uniform float aperture;
uniform float drift;
uniform sampler2D tissueTex;
out vec4 fragColor;

// Adjacent arc samples in a single texel. The radial profile depends
// only on azimuth. The two guard columns close the angular seam.
vec4 draw(vec2 pixel) {
    ivec2 i = ivec2((int(pixel.x)+1535)%1536,int(pixel.y));
    vec4 a = texelFetch(tissueTex,i,0);
    vec4 b = texelFetch(tissueTex,ivec2(i.x,min(i.y+1,255)),0);
    return vec4(a.x,b.x,a.z,a.w);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
