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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float incline;
uniform float lift;
uniform sampler2D boundsTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    int groupId = int(pixel.x)/64;
    int viewId = int(pixel.y)/48;
    vec2 tile = floor(pixel)-vec2(64.0*float(groupId),48.0*float(viewId));
    vec2 lo = tile/vec2(32.0,24.0)-vec2(1.0);
    vec2 hi = lo+vec2(1.0/32.0,1.0/24.0);
    vec4 words = vec4(0.0);
    for (int lane = 0; lane<4; lane++) {
        uint bits = 0u;
        for (int j = 0; j<20; j++) {
            int id = 80*groupId+20*lane+j;
            vec4 clipBox = texelFetch(boundsTex,ivec2(viewId,id),0);
            vec2 reach = min(hi-clipBox.xy,clipBox.zw-lo);
            if (min(reach.x,reach.y)>=0.0) { bits = bits | (1u<<uint(j)); }
        }
        words[lane] = float(bits);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
