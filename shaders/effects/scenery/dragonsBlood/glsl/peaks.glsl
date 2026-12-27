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
uniform float spread;
uniform float wind;
uniform float veil;
uniform float resin;
uniform float sunset;
uniform float focus;
uniform float motes;
uniform highp sampler2D blockTex;
out vec4 fragColor;

// Include a shared vertex on every border. A ray in one cell can
// safely cross the surrounding ring without skipping a higher slab.
vec4 draw(vec2 px) {
    vec4 top = vec4(-100.0);
    for (int i = -4; i <= 4; i++) {
        for (int j = -4; j <= 4; j++) {
            int ring = max(abs(i),abs(j));
            float h = texelFetch(blockTex,clamp(ivec2(px)+ivec2(i,j),ivec2(0),ivec2(159,167)),0).x;
            if (ring == 0) { top.x = h; }
            if (ring <= 1) { top.y = max(top.y,h); }
            if (ring <= 2) { top.z = max(top.z,h); }
            top.w = max(top.w,h);
        }
    }
    return top;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
