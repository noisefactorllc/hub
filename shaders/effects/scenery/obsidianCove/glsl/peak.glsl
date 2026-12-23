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
uniform float surf;
uniform float foam;
uniform float basalt;
uniform float horizonGlow;
uniform float mist;
uniform float exposure;
uniform sampler2D tideTex;
out vec4 fragColor;

// The shared border belongs to both tiles, including at the wrap.
vec4 draw(vec2 pixel) {
    ivec2 base = ivec2(floor(pixel)*8.0);
    float top = -1.0;
    for (int y = 0; y<=8; y++) {
        for (int x = 0; x<=8; x++) {
            vec2 h = texelFetch(tideTex,ivec2(base.x+x,(base.y+y)%576),0).xy;
            top = max(top,max(h.x,h.y));
        }
    }
    return vec4(top+0.00001,0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
