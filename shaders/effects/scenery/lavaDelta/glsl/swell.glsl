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
uniform sampler2D seaTex;
out vec4 fragColor;

// Keep the bilinear patch together for a single fetch per ray cell.
vec4 draw(vec2 pixel) {
    ivec2 a = ivec2(pixel);
    ivec2 b = (a+ivec2(1))%ivec2(640,640);
    return vec4(texelFetch(seaTex,a,0).x,texelFetch(seaTex,ivec2(b.x,a.y),0).x,
                texelFetch(seaTex,ivec2(a.x,b.y),0).x,texelFetch(seaTex,b,0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
