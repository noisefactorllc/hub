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
uniform sampler2D listTex;
out vec4 fragColor;

// Both eyes reuse the same packed tile coordinates. A lane names
// every occupied group in its strip in strictly near-to-far order.
vec4 draw(vec2 pixel) {
    ivec2 tile = ivec2(pixel);
    vec3 rows = vec3(0.0);
    for (int y = 0; y < 2; y++) {
        float bits = 0.0;
        for (int x = 15; x >= 0; x--) {
            vec4 entry = texelFetch(listTex,ivec2(tile.x+x*72,96*(tile.y/48)+48*y+tile.y%48),0);
            bits = 2.0*bits+step(0.5,dot(entry,vec4(1.0)));
        }
        rows[y] = bits;
    }
    return vec4(rows,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
