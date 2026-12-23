#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float orbit;
uniform float track;
uniform float altitude;
uniform float starlight;
uniform float lamps;
uniform float brass;
uniform float polish;
uniform float motes;
uniform sampler2D worldTex;
in vec2 v_texCoord;
out vec4 fragColor;

vec3 softThresh(vec3 c, float th) {
    float l = max(c.r, max(c.g, c.b));
    return max(c - vec3(th * 0.72), vec3(0.0)) * smoothstep(th, th + 0.55, l);
}

vec4 draw(vec2 uv) {
    ivec2 size = ivec2(textureSize(worldTex,0));
    ivec2 p = ivec2(uv*vec2(size)-vec2(0.49));
    vec3 sum = vec3(0.0);
    for (int i = 0; i<4; i++) {
        ivec2 cell = clamp(p+ivec2(i%2,i/2),ivec2(0),size-ivec2(1));
        sum += softThresh(texelFetch(worldTex,cell,0).rgb,0.514);
    }
    return vec4(sum*0.25,1.0);
}

void main() { fragColor = draw(v_texCoord); }
