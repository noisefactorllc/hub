#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float sunset;
uniform float lightning;
uniform float rain;
uniform float spines;
uniform float wind;
uniform float blossoms;
uniform float petals;
uniform float focus;
uniform sampler2D bedTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(pixel)*4;
    float highest = -100.0;
    for (int k = 0; k < 25; k++) {
        ivec2 coord = ivec2(min(639,base.x+k%5),min(639,base.y+k/5));
        highest = max(highest,texelFetch(bedTex,coord,0).x);
    }
    return vec4(highest);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
