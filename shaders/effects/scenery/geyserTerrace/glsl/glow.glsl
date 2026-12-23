#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;

uniform vec2 resolution;
uniform float sunlight;
uniform sampler2D worldTex;
in vec2 v_texCoord;
out vec4 fragColor;

vec3 softKey(vec3 c, float th) {
    float l = max(c.r, max(c.g, c.b));
    return max(c - vec3(th * 0.76), vec3(0.0)) * smoothstep(th, th + 0.55, l);
}

void main() {
    vec2 uv = v_texCoord;
    vec2 px = 1.0 / max(resolution, vec2(1.0));
    float th = mix(0.95, 0.78, clamp(sunlight, 0.0, 1.0));
    vec3 acc = softKey(texture(worldTex, uv).rgb, th) * 0.28;
    acc += softKey(texture(worldTex, clamp(uv + vec2(px.x * 2.5, 0.0), vec2(0.001), vec2(0.999))).rgb, th) * 0.13;
    acc += softKey(texture(worldTex, clamp(uv - vec2(px.x * 2.5, 0.0), vec2(0.001), vec2(0.999))).rgb, th) * 0.13;
    acc += softKey(texture(worldTex, clamp(uv + vec2(0.0, px.y * 2.5), vec2(0.001), vec2(0.999))).rgb, th) * 0.13;
    acc += softKey(texture(worldTex, clamp(uv - vec2(0.0, px.y * 2.5), vec2(0.001), vec2(0.999))).rgb, th) * 0.13;
    acc += softKey(texture(worldTex, clamp(uv + vec2(px.x * 4.5, px.y * 4.5), vec2(0.001), vec2(0.999))).rgb, th) * 0.05;
    acc += softKey(texture(worldTex, clamp(uv + vec2(-px.x * 4.5, px.y * 4.5), vec2(0.001), vec2(0.999))).rgb, th) * 0.05;
    acc += softKey(texture(worldTex, clamp(uv + vec2(px.x * 4.5, -px.y * 4.5), vec2(0.001), vec2(0.999))).rgb, th) * 0.05;
    acc += softKey(texture(worldTex, clamp(uv + vec2(-px.x * 4.5, -px.y * 4.5), vec2(0.001), vec2(0.999))).rgb, th) * 0.05;
    fragColor = vec4(acc, 1.0);
}
