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
uniform float rain;
uniform float lanterns;
uniform float mist;
uniform float wind;
uniform float focus;
uniform sampler2D spanTex;
uniform sampler2D planeTex;
out vec4 fragColor;

// Match the group ordering in the ray walk. Each lane stores a
// lossless set of candidate branches in the shared tile surface.
vec4 draw(vec2 pixel) {
    int x = int(pixel.x)+1152*((int(pixel.y)/48)%2);
    int y = int(pixel.y)%48+48*(int(pixel.y)/96);
    int groupRow = x/72+32*(y/48);
    vec4 column = texelFetch(spanTex,ivec2(x%72,groupRow),0);
    vec4 row = texelFetch(spanTex,ivec2(72+y%48,groupRow),0);
    vec4 bits = vec4(0.0);
    for (int i = 0; i<4; i++) {
        bits[i] = float(uint(column[i]) & uint(row[i]));
    }
    if (y>=96) { return bits; }
    // Outer bins also collect rays beyond the nominal film on very
    // wide or tall canvases. Their rectangular bounds are sufficient.
    int tx = x%72;
    int ty = y%48;
    if (tx==0 || tx==71 || ty==0 || ty==47) { return bits; }
    vec2 center = vec2(float(tx)-35.5,float(ty)-23.5);
    for (int k = 0; k<4; k++) {
        uint mask = uint(bits[k]);
        uint keep = 0u;
        for (int j = 0; j<16; j++) {
            if (mask==0u) { break; }
            uint bit = mask & (~mask+1u);
            int index = int(floatBitsToUint(float(bit)) >> 23u)-127;
            mask = mask & (mask-1u);
            int id = (x/72)*64+16*k+index;
            vec4 strip = texelFetch(planeTex,ivec2(id,y/48),0);
            if (abs(dot(center,strip.xy)+strip.z)<=strip.w) { keep = keep | bit; }
        }
        bits[k] = float(keep);
    }
    return bits;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
