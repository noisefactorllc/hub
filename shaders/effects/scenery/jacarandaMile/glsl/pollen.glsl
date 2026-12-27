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
uniform float flowers;
uniform float breeze;
uniform float sunlight;
uniform float petals;
uniform float wetness;
uniform float lamps;
uniform sampler2D driftTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    float block = floor(pixel.x/32.0);
    vec2 intervals = vec2(16.0);
    vec2 tile = floor(pixel)-vec2(32.0*block,0.0);
    vec2 lo = tile/intervals-vec2(1.0);
    vec2 hi = lo+vec2(1.0)/intervals;
    vec2 low = vec2(1.0)-abs(lo);
    vec2 high = vec2(1.0)-abs(hi);
    float guard = 0.127+0.011*petals;
    vec4 words = vec4(0.0);
    for (int lane = 0; lane < 4; lane++) {
        uint bits = 0u;
        for (int j = 0; j < 20; j++) {
            int id = int(block)*80+lane*20+j;
            vec4 p = texelFetch(driftTex,ivec2(id,0),0);
            if (p.a < 0.001) { continue; }
            // Fold both directions into the same angular cells. Include
            // each possible copy along the avenue before depth testing.
            float z = abs(p.z);
            float other = 40.0-z;
            vec2 a = p.xy*low-z*lo;
            vec2 b = z*hi-p.xy*high;
            vec2 c = p.xy*low-other*lo;
            vec2 e = other*hi-p.xy*high;
            float first = min(min(a.x,b.x),min(a.y,b.y));
            float second = min(min(c.x,e.x),min(c.y,e.y));
            if (max(first,second)> -guard) { bits = bits | (1u<<uint(j)); }
        }
        words[lane] = float(bits);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
