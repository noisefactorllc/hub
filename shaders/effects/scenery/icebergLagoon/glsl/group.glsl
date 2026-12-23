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
uniform float icebergs;
uniform float glacierBlue;
uniform float ripples;
uniform float twilight;
uniform float warmth;
uniform sampler2D floeTex;
out vec4 fragColor;

// Enclose adjacent shards together. Keep the last block distinct from
// the smaller stones in the shallows.
vec4 draw(vec2 pixel) {
    int row = int(pixel.y);
    int first = row*5;
    int count = 5;
    if (row>=21) { first = 105+(row-21)*4; count = 4; }
    vec3 low = vec3(200.0);
    vec3 high = vec3(-200.0);
    for (int j = 0; j<count; j++) {
        vec4 s = texelFetch(floeTex,ivec2(0,first+j),0);
        low = min(low,s.xyz-vec3(s.w));
        high = max(high,s.xyz+vec3(s.w));
    }
    if (pixel.x<1.0) { return vec4(0.5*(high+low),float(first)); }
    return vec4(0.5*(high-low),float(first+count));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
