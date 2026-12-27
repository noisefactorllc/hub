#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float surge;
uniform float altitude;
uniform float sunrays;
uniform float kelpGlow;
uniform float clarity;
uniform float school;
uniform float plankton;
uniform sampler2D branchTex;
out vec4 fragColor;

// A tile has a small set of occupied stipe intervals. All bits in each
// lane survive the round trip through a single floating-point channel.
vec4 draw(vec2 pixel) {
    int group = int(pixel.x)/96;
    vec2 tile = vec2(float(int(pixel.x)%96),floor(pixel.y));
    bool rear = int(pixel.x)%96>=48;
    int row = int(pixel.y)/72;
    vec2 middle = vec2(float(int(pixel.x)%96)+0.5,pixel.y-72.0)*vec2(0.1875,0.3333333333)-vec2(9.0,0.0);
    vec4 result = vec4(0.0);
    for (int k = 0; k<4; k++) {
        uint word = 0u;
        for (int i = 0; i<24; i++) {
            vec4 b = texelFetch(branchTex,ivec2(group*96+k*24+i,row),0);
            vec2 c = vec2(0.0);
            if (row==1) {
                vec2 err = abs(middle-b.xy);
                err.y = min(err.y,24.0-err.y);
                c = b.zw+vec2(0.09375,0.16666667)-err;
            } else {
                // The camera row carries a pair of integer tile bounds
                // in each channel. The sunlight row is left uncompressed.
                vec4 behind = floor(b*(1.0/128.0));
                vec4 box = b-128.0*behind;
                if (rear) { box = behind; }
                c = min(tile-box.xy,box.zw-tile);
            }
            if (min(c.x,c.y)>=0.0) { word = word | (1u<<uint(i)); }
        }
        result[k] = float(word);
    }
    return result;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
