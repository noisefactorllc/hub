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
uniform sampler2D benchTex;
uniform sampler2D seaTex;
out vec4 fragColor;

// One cell spans whole intervals of both maps. Include the extra
// sample at either edge for interpolation across a cell boundary.
vec4 draw(vec2 pixel) {
    int x = int(pixel.x)-244;
    int y = int(pixel.y);
    float high = -2.0;
    if (x<48) {
        int lo = x*6+383;
        int hi = 767;
        if (x< -64) {
            lo = -390-x*6;
            hi = 304;
        }
        for (int j = 0; j<8; j++) {
            int z = (y*6+959+j)%960;
            for (int i = 0; i<8; i++) {
                int k = clamp(min(lo,hi-1)+i,0,hi);
                high = max(high,texelFetch(benchTex,ivec2(k,z),0).x);
            }
        }
    }
    float peak = high;
    high = -2.0;
    if (x>= -12) {
        for (int j = 0; j<6; j++) {
            int z = (y*4+639+j)%640;
            for (int i = 0; i<6; i++) {
                int k = (x*4+639+i)%640;
                high = max(high,texelFetch(seaTex,ivec2(k,z),0).x);
            }
        }
    }
    return vec4(peak,high,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
