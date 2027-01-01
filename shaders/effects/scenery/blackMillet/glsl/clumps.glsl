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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float wind;
uniform float ember;
uniform sampler2D boundsTex;
uniform sampler2D bristleTex;
out vec4 fragColor;

// Store horizontal and vertical spans separately. Intersecting the two
// bit sets gives the rectangle test for a tile. Kernel heads occupy the
// first rows, followed by pages of stalks.
vec4 draw(vec2 pixel) {
    int x = int(pixel.x);
    int row = int(pixel.y);
    int axis = x<96 ? 0 : 1;
    int cell = x-96*axis;
    int extent = axis==0 ? 96 : 80;
    float a = float(cell-extent/2)/32.0;
    float b = a+0.03125;
    if (cell==0) { a = -100.0; }
    if (cell==extent-1) { b = 100.0; }
    bool kernels = row<140;
    if (kernels) {
        int stem = row<68 ? row : row+172;
        vec4 hull = texelFetch(boundsTex,ivec2(0,stem*4+1),0);
        if (a>=hull[axis+2] || b<=hull[axis]) { return vec4(0.0); }
    }
    vec4 masks = vec4(0.0);
    for (int k = 0; k<4; k++) {
        if (kernels && k==3) { break; }
        uint bits = 0u;
        for (int j = 0; j<24; j++) {
            int id = k*24+j;
            vec4 rect;
            if (kernels) { rect = texelFetch(bristleTex,ivec2(id,row),0); }
            else { rect = texelFetch(boundsTex,ivec2(0,(row-140)*96+id),0); }
            if (a<rect[axis+2] && b>rect[axis]) {
                bits = bits | (1u<<uint(j));
            }
        }
        masks[k] = float(bits);
    }
    return masks;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
