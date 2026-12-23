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
uniform float sunbeams;
uniform float caustics;
uniform float coral;
uniform float clarity;
uniform float surface;
uniform sampler2D boxTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    vec4 box = texelFetch(boxTex,ivec2(0,int(pixel.y)),0);
    for (int j = 1; j<12; j++) {
        vec4 arm = texelFetch(boxTex,ivec2(j,int(pixel.y)),0);
        box = vec4(min(box.xy,arm.xy),max(box.zw,arm.zw));
    }
    return box;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
