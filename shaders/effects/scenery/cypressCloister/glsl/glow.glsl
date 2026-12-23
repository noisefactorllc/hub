#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;

uniform sampler2D worldTex;
uniform vec2 resolution;

in vec2 v_texCoord;
out vec4 fragColor;

vec3 softKey(vec3 c) {
    float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
    float w = smoothstep(0.92, 2.05, l);
    return c * w;
}

void main() {
    vec2 px = 1.0 / max(resolution, vec2(1.0));
    vec3 acc = vec3(0.0);
    acc += softKey(texture(worldTex, v_texCoord).rgb) * 0.24;
    acc += softKey(texture(worldTex, clamp(v_texCoord + vec2(px.x * 2.5, 0.0), vec2(0.001), vec2(0.999))).rgb) * 0.13;
    acc += softKey(texture(worldTex, clamp(v_texCoord - vec2(px.x * 2.5, 0.0), vec2(0.001), vec2(0.999))).rgb) * 0.13;
    acc += softKey(texture(worldTex, clamp(v_texCoord + vec2(0.0, px.y * 2.5), vec2(0.001), vec2(0.999))).rgb) * 0.13;
    acc += softKey(texture(worldTex, clamp(v_texCoord - vec2(0.0, px.y * 2.5), vec2(0.001), vec2(0.999))).rgb) * 0.13;
    acc += softKey(texture(worldTex, clamp(v_texCoord + vec2(px.x * 4.5, px.y * 4.5), vec2(0.001), vec2(0.999))).rgb) * 0.06;
    acc += softKey(texture(worldTex, clamp(v_texCoord + vec2(-px.x * 4.5, px.y * 4.5), vec2(0.001), vec2(0.999))).rgb) * 0.06;
    acc += softKey(texture(worldTex, clamp(v_texCoord + vec2(px.x * 4.5, -px.y * 4.5), vec2(0.001), vec2(0.999))).rgb) * 0.06;
    acc += softKey(texture(worldTex, clamp(v_texCoord + vec2(-px.x * 4.5, -px.y * 4.5), vec2(0.001), vec2(0.999))).rgb) * 0.06;
    fragColor = vec4(acc, 1.0);
}
