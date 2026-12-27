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
uniform highp sampler2D binTex;
out vec4 fragColor;

// Project the live branch bounds into a screen grid. Pack the banks in
// separate channels, preserving all overlaps even between distant roots.
uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

vec4 draw(vec2 pixel) {
    int band = int(pixel.y);
    float x = (pixel.x-192.0)/55.5;
    vec4 field = vec4(0.0);
    for (int i = 0; i<2; i++) {
        uint rows = 0u;
        float z = 3.417-1.211*float(i);
        int base = int(floor((x+1.65*(travel-0.5)/z)/0.231))+10;
        int first = max(0,base-3);
        int stop = min(20,base+4);
        if (rigChanged()) {
            first = 0;
            stop = 20;
        }
        for (int cell = first; cell<stop; cell++) {
            int row = i*20+cell;
            vec4 masks = texelFetch(binTex,ivec2(row,band),0);
            vec4 cols = texelFetch(binTex,ivec2(row,int(pixel.x)+128),0);
            uint overlap = (uint(masks.x)&uint(cols.x)) | (uint(masks.y)&uint(cols.y)) | (uint(masks.z)&uint(cols.z));
            if (overlap!=0u) { rows = rows | (1u<<uint(cell)); }
        }
        field[i] = float(rows);
    }
    return field;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
