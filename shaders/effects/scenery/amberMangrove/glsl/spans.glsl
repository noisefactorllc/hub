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
uniform float sunbeams;
uniform float canopy;
uniform float ripples;
uniform float mist;
uniform float tannin;
uniform sampler2D boundsTex;
out vec4 fragColor;

// Horizontal and vertical coverage are separable. Test each limb
// once per column and once per row, then intersect the packed masks.
vec4 draw(vec2 pixel) {
    int groupId = int(pixel.y)%54;
    int eye = int(pixel.y)/54;
    int axis = 0;
    if (pixel.x>=72.0) { axis = 1; }
    float value = floor(pixel.x)-72.0*float(axis);
    ivec2 first = ivec2((groupId%27)*64,(groupId/27)*2+eye);
    vec4 groups = vec4(0.0);
    for (int k = 0; k<4; k++) {
        float bits = 0.0;
        for (int j = 15; j>=0; j--) {
            vec4 box = texelFetch(boundsTex,first+ivec2(16*k+j,0),0);
            float gap = min(value-box[axis],box[axis+2]-value);
            bits = bits*2.0+step(0.0,gap);
        }
        groups[k] = bits;
    }
    return groups;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
