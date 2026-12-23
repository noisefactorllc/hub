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
uniform sampler2D fieldTex;
uniform sampler2D sunTex;
out vec4 fragColor;

vec4 draw(vec2 px) {
    // Pack the neighbouring solar depths below the terrain cells.
    // The dust march can then filter visibility with one read per step.
    if (px.y >= 768.0) {
        if (px.x >= 512.0) { return vec4(0.0); }
        ivec2 v = min(ivec2(px)-ivec2(0,768),ivec2(510,254));
        return vec4(texelFetch(sunTex,v,0).x,texelFetch(sunTex,v+ivec2(1,0),0).x,
                    texelFetch(sunTex,v+ivec2(0,1),0).x,texelFetch(sunTex,v+ivec2(1,1),0).x);
    }
    ivec2 v = min(ivec2(px),ivec2(766));
    return vec4(texelFetch(fieldTex,v,0).x,texelFetch(fieldTex,v+ivec2(1,0),0).x,
                texelFetch(fieldTex,v+ivec2(0,1),0).x,texelFetch(fieldTex,v+ivec2(1,1),0).x);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
