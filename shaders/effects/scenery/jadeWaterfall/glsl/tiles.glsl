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
uniform float cascades;
uniform float emerald;
uniform float sunbeams;
uniform float moss;
uniform float mist;
uniform float warmth;
uniform sampler2D stemTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    int page = int(pixel.x)/56;
    vec2 tile = floor(pixel)-vec2(56.0*float(page),0.0);
    vec2 intervals = vec2(28.0,21.0);
    vec2 lo = tile/intervals-vec2(1.0);
    vec2 hi = lo+vec2(1.0)/intervals;
    vec2 low = vec2(1.0)-abs(lo);
    vec2 high = vec2(1.0)-abs(hi);
    vec2 h = sqrt(high*high+hi*hi);
    vec2 l = sqrt(low*low+lo*lo);
    vec4 words = vec4(0.0);
    for (int lane = 0; lane<4; lane++) {
        uint mask = 0u;
        for (int j = 0; j<24; j++) {
            int k = page*96+lane*24+j;
            vec4 a = texelFetch(stemTex,ivec2(k,0),0);
            vec4 b = texelFetch(stemTex,ivec2(k,1),0);
            if (max(a.z,b.z)+a.w<0.0 || min(a.z,b.z)-a.w>22.0) { continue; }
            vec2 nearL = max(a.xy*low-a.z*lo,b.xy*low-b.z*lo)+l*a.w;
            vec2 nearR = max(a.z*hi-a.xy*high,b.z*hi-b.xy*high)+h*a.w;
            if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))>=-0.004) {
                mask = mask | (1u<<uint(j));
            }
        }
        words[lane] = float(mask);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
