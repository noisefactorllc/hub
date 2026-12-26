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
uniform highp sampler2D hillTex;
out vec4 fragColor;

// The envelope holds actual terrain and flame height. Use it to skip
// groups of samples in valleys hidden below the ray.
vec4 draw(vec2 pixel) {
    int x = int(pixel.x);
    int y = int(pixel.y)*4;
    vec4 bounds = vec4(0.0);
    for (int i = 0; i<4; i++) {
        vec4 h = texelFetch(hillTex,ivec2(x,y+i),0);
        bounds[i] = h.x+0.883*h.y+0.067;
    }
    return bounds;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
