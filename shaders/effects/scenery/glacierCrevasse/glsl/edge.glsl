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
uniform float subsurface;
uniform float glaze;
uniform float spindrift;
uniform float motes;
uniform float focus;
uniform sampler2D iceTex;
out vec4 fragColor;

// Upper bounds for the left wall and cap, lower bounds for the right
// wall and vault. Include the far edge and wrap at the end of the ice.
vec4 draw(vec2 px) {
    ivec2 lo = 4*ivec2(px);
    vec4 hi = vec4(-32.0);
    for (int j = 0; j <= 4; j++) {
        for (int i = 0; i <= 4; i++) {
            ivec2 v = ivec2(min(lo.x+i,383),(lo.y+j)%768);
            vec4 h = texelFetch(iceTex,v,0);
            hi = max(hi,h*vec4(1.0,-1.0,-1.0,1.0));
        }
    }
    return hi*vec4(1.0,-1.0,-1.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
