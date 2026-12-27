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
uniform float fill;
uniform float pressure;
uniform float lamps;
uniform float weather;
uniform float focus;
uniform float motes;
uniform sampler2D poseTex;
out vec4 fragColor;

// Cull each moving cluster as a unit. Include the full tilt of every member.
vec4 draw(vec2 pixel) {
    int first = int(pixel.y)*9;
    vec3 lo = vec3(10000.0);
    vec3 hi = vec3(-10000.0);
    for (int j = 0; j < 9; j++) {
        int i = first+j;
        vec3 p = texelFetch(poseTex,ivec2(0,i),0).xyz;
        vec4 u = texelFetch(poseTex,ivec2(1,i),0);
        vec4 v = texelFetch(poseTex,ivec2(2,i),0);
        vec4 w = texelFetch(poseTex,ivec2(3,i),0);
        vec3 r = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*w.w;
        lo = min(lo,p-r);
        hi = max(hi,p+r);
    }
    if (pixel.x < 1.0) { return vec4(lo-vec3(0.002),float(first)); }
    return vec4(hi+vec3(0.002),float(first+9));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
