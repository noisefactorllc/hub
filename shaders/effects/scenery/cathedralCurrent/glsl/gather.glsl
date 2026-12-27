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
uniform float pulse;
uniform float tide;
uniform float radiance;
uniform float sunlight;
uniform float coral;
uniform float particles;
uniform float focus;
uniform highp sampler2D foldTex;
out vec4 fragColor;

float square(float a) { return a*a; }
// One bit per neighboring lobe. Include the tile half-size, plus
// antialiasing at the most distant supported view of the primary bell.
vec4 draw(vec2 pixel) {
    int row = int(pixel.y);
    int arm = int(pixel.x)/64;
    float x = (pixel.x-64.0*float(arm)-32.0)*0.03125;
    float y = float(row-3)*0.054;
    uint mask = 0u;
    for (int k = 0; k<21; k++) {
        int j = row+k/3-3;
        if (j<0 || j>=52) { continue; }
        vec4 center = texelFetch(foldTex,ivec2(arm*3+k%3,j),0);
        if (center.w<0.0001) { continue; }
        vec2 gap = max(abs(center.xy-vec2(x,y))-vec2(0.0157,0.0271),vec2(0.0));
        if (dot(gap,gap)<square(center.w+0.0221)) { mask = mask | (1u<<uint(k)); }
    }
    return vec4(float(mask),0.0,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
