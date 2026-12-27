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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float heave;
uniform float wash;
uniform sampler2D poseTex;
out vec4 fragColor;

// Bounds for both directions along the shore. An oblique ray can
// first pass through a corner of the adjacent hexagonal row.
vec4 draw(vec2 pixel) {
    int row = int(pixel.y);
    vec2 forward = vec2(-97.0);
    vec2 rear = vec2(-97.0);
    for (int j = 0; j<80; j++) {
        vec2 span = vec2(-97.0);
        for (int i = 0; i<72; i++) {
            float h = texelFetch(poseTex,ivec2(i,j),0).x;
            if (h> -1.71) { span.x = max(span.x,float(i)-34.81); }
            span.y = max(span.y,h+0.071);
        }
        if (j>=row-1) { forward = max(forward,span); }
        if (j<=row+1) { rear = max(rear,span); }
    }
    return vec4(forward,rear);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
