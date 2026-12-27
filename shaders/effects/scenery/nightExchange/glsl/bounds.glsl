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
uniform float energy;
uniform float transit;
uniform sampler2D poseTex;
out vec4 fragColor;

// Conservative world bounds of each oriented member.
vec4 draw(vec2 pixel) {
    int i = int(pixel.y);
    if (pixel.x<1.0) { return texelFetch(poseTex,ivec2(0,i),0); }
    vec4 u = texelFetch(poseTex,ivec2(1,i),0);
    vec4 v = texelFetch(poseTex,ivec2(2,i),0);
    vec4 w = texelFetch(poseTex,ivec2(3,i),0);
    vec3 ext = abs(u.xyz)*u.w+abs(v.xyz)*v.w+abs(w.xyz)*w.w;
    return vec4(ext+vec3(0.002),1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
