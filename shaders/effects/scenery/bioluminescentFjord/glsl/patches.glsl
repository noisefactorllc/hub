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
uniform sampler2D wallTex;
out vec4 fragColor;

// A single load returns the full bilinear cliff patch for a primary,
// reflected or shadow ray. Keep both slopes tied to the same profile.
vec4 draw(vec2 pixel) {
    ivec2 a = ivec2(pixel);
    ivec2 b = ivec2(min(a.x+1,639),(a.y+1)%960);
    return vec4(texelFetch(wallTex,a,0).x,texelFetch(wallTex,ivec2(b.x,a.y),0).x,
                texelFetch(wallTex,ivec2(a.x,b.y),0).x,texelFetch(wallTex,b,0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
