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
uniform sampler2D edgeTex;
out vec4 fragColor;

vec4 draw(vec2 px) {
    vec4 cap = vec4(-32.0);
    for (int j = -3; j <= 3; j++) {
        for (int i = -3; i <= 3; i++) {
            ivec2 v = ivec2(clamp(int(px.x)+i,0,95),(int(px.y)+192+j)%192);
            vec4 h = texelFetch(edgeTex,v,0);
            cap = max(cap,h*vec4(1.0,-1.0,-1.0,1.0));
        }
    }
    return cap*vec4(1.0,-1.0,-1.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
