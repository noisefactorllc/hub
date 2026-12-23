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
uniform float canopy;
uniform float sunbeams;
uniform float leaves;
uniform float mist;
uniform float warmth;
uniform sampler2D spanTex;
uniform sampler2D planeTex;
out vec4 fragColor;

// Intersect the precomputed row and column coverage for each tile.
vec4 draw(vec2 pixel) {
    int groupId = int(pixel.x)/64+24*(int(pixel.y)/44);
    int x = int(pixel.x)%64;
    int y = int(pixel.y)%44;
    vec4 columns = texelFetch(spanTex,ivec2(x,groupId),0);
    vec4 rows = texelFetch(spanTex,ivec2(y+64,groupId),0);
    vec4 bits = vec4(0.0);
    for (int i = 0; i<4; i++) {
        bits[i] = float(uint(columns[i]) & uint(rows[i]));
    }
    // Outer bins also collect rays beyond the nominal film on very
    // wide or tall canvases. Their rectangular bounds are sufficient.
    if (x==0 || x==63 || y==0 || y==43) { return bits; }
    vec2 center = vec2(float(x)-31.5,float(y)-21.5);
    for (int k = 0; k<4; k++) {
        uint mask = uint(bits[k]);
        uint keep = 0u;
        for (int j = 0; j<16; j++) {
            if (mask==0u) { break; }
            uint bit = mask & (~mask+1u);
            int index = int(floatBitsToUint(float(bit)) >> 23u)-127;
            mask = mask & (mask-1u);
            int id = (groupId%24)*64+16*k+index;
            vec4 strip = texelFetch(planeTex,ivec2(id,groupId/24),0);
            if (abs(dot(center,strip.xy)+strip.z)<=strip.w) { keep = keep | bit; }
        }
        bits[k] = float(keep);
    }
    return bits;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
