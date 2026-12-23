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
uniform float rift;
uniform float sunHeight;
uniform float dust;
uniform float wind;
uniform float ash;
uniform float unfold;
uniform float upheaval;
uniform float particles;
uniform float focus;
uniform float aperture;
out vec4 fragColor;

uniform sampler2D blockTex;

// Each row encloses one group of moving solids. The inverse basis has
// determinant one, so its cofactors give exact extents even for leaning walls.
vec4 draw(vec2 pixel) {
    int groupId = int(pixel.y);
    int first = groupId*10;
    int count = 9;
    if (groupId == 0 || groupId == 5 || groupId == 6) { count = 10; }
    if (groupId == 7) { count = 8; }
    if (groupId == 1 || (groupId >= 8 && groupId < 12)) { count = 7; }
    vec3 lo = vec3(500.0);
    vec3 hi = vec3(-500.0);
    for (int j = 0; j < count; j++) {
        int i = first+j;
        vec3 center = texelFetch(blockTex,ivec2(0,i),0).xyz;
        vec4 u = texelFetch(blockTex,ivec2(1,i),0);
        vec4 v = texelFetch(blockTex,ivec2(2,i),0);
        vec4 w = texelFetch(blockTex,ivec2(3,i),0);
        vec3 extent = abs(cross(v.xyz,w.xyz))*u.w+abs(cross(w.xyz,u.xyz))*v.w+abs(cross(u.xyz,v.xyz))*w.w;
        lo = min(lo,center-extent);
        hi = max(hi,center+extent);
    }
    if (pixel.x < 1.0) { return vec4(lo-vec3(0.002),float(first)); }
    return vec4(hi+vec3(0.002),float(first+count));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
