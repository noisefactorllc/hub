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
uniform float surf;
uniform float sheen;
uniform float twilight;
uniform float incandescence;
uniform float steam;
uniform float ejecta;
uniform sampler2D sparksTex;
out vec4 fragColor;

vec4 draw(vec2 pixel) {
    float block = floor(pixel.x/32.0);
    vec2 intervals = vec2(16.0);
    vec2 tile = floor(pixel)-vec2(32.0*block,0.0);
    vec2 lo = tile/intervals-vec2(1.0);
    vec2 hi = lo+vec2(1.0)/intervals;
    vec2 low = vec2(1.0)-abs(lo);
    vec2 high = vec2(1.0)-abs(hi);
    float guard = 0.079+0.051*ejecta;
    vec4 words = vec4(0.0);
    for (int lane = 0; lane < 4; lane++) {
        uint bits = 0u;
        for (int j = 0; j < 20; j++) {
            int id = int(block)*80+lane*20+j;
            vec4 p = texelFetch(sparksTex,ivec2(id,0),0);
            if (p.a < 0.001 || p.z < 0.0) { continue; }
            vec2 a = p.xy*low-p.z*lo;
            vec2 b = p.z*hi-p.xy*high;
            if (min(min(a.x,b.x),min(a.y,b.y))> -guard) { bits = bits | (1u<<uint(j)); }
        }
        words[lane] = float(bits);
    }
    return words;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
