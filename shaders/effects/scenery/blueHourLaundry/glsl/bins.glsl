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
uniform float wind;
uniform float lamps;
uniform float wetness;
uniform float twilight;
uniform float focus;
uniform float motes;
uniform highp sampler2D extentTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    int group = int(floor(pixel.x/80.0));
    vec2 lo = (floor(pixel)-vec2(80.0*float(group)+40.0,20.0))*0.03125;
    vec2 hi = lo+vec2(0.03125);
    // The outer buckets include rays beyond the nominal field of view.
    if (lo.x < -1.249) { lo.x = -99.0; }
    if (lo.y < -0.624) { lo.y = -99.0; }
    if (hi.x > 1.249) { hi.x = 99.0; }
    if (hi.y > 1.374) { hi.y = 99.0; }
    vec4 mask = vec4(0.0);
    for (int c = 0; c < 4; c++) {
        uint flags = 0u;
        for (int j = 0; j < 24; j++) {
            int i = group*96+c*24+j;
            if (i >= 216) { break; }
            int row = i/12;
            vec4 span = texelFetch(extentTex,ivec2(i-row*12,row),0);
            if (span.z >= lo.x && span.x < hi.x && span.w >= lo.y && span.y < hi.y) {
                flags = flags | (1u << uint(j));
            }
        }
        mask[c] = float(flags);
    }
    return mask;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
