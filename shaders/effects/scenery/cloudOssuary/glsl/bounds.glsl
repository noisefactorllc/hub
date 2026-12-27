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
uniform float breath;
uniform float curl;
uniform highp sampler2D poseTex;
out vec4 fragColor;

// Cull each moving cluster as a unit. Include the full tilt of every member.
vec4 draw(vec2 pixel) {
    int row = int(pixel.y)/2;
    int left = 18;
    if (row>=5) { left = 15; }
    int first = 26*row;
    int count = left;
    if (int(pixel.y)%2==1) { first += left; count = 26-left; }
    vec3 lo = vec3(10000.0);
    vec3 hi = vec3(-10000.0);
    for (int j = 0; j < count; j++) {
        int i = first+j;

        vec4 a = texelFetch(poseTex,ivec2(0,i),0);
        vec4 b = texelFetch(poseTex,ivec2(1,i),0);
        lo = min(lo,min(a.xyz-vec3(a.w),b.xyz-vec3(b.w)));
        hi = max(hi,max(a.xyz+vec3(a.w),b.xyz+vec3(b.w)));
    }
    if (pixel.x < 1.0) { return vec4(lo-vec3(0.002),float(first)); }
    return vec4(hi+vec3(0.002),float(first+count));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
