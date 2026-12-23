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
uniform float lichen;
uniform float foliage;
uniform float ripples;
uniform float stars;
uniform sampler2D stemsTex;
out vec4 fragColor;

// Min/max of all possible stems at each depth plane, including
// the horizontal neighbours reached by the longest bent sedges.
vec2 reachOf(ivec2 a, ivec2 way) {
    float lo = 100.0;
    float hi = -9.0;
    for (int i = -3; i<=3; i++) {
        ivec2 q = clamp(a+i*way,ivec2(0),ivec2(511));
        vec4 f = texelFetch(stemsTex,q,0);
        if (f.x<0.0) { continue; }
        float h = 0.013+0.023*f.z;
        if (f.w>2.5) { h = 0.019+0.073*f.z*f.z; }
        lo = min(lo,f.x);
        hi = max(hi,f.x+h);
    }
    return vec2(lo,hi);
}
// Rows along x and rows along z.
vec4 draw(vec2 pixel) {
    ivec2 a = ivec2(pixel);
    return vec4(reachOf(a,ivec2(1,0)),reachOf(a,ivec2(0,1)));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
