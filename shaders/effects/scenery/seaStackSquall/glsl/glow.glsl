#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT
precision highp float;
precision highp int;
precision highp sampler2D;

uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float swell;
uniform float squall;
uniform float horizonBreak;
uniform float spray;
uniform float basalt;
uniform float drift;
uniform float exposure;

uniform sampler2D worldTex;
in vec2 v_texCoord;
out vec4 fragColor;

// Extract storm horizon break and surf foam highlights for atmospheric glow
vec3 softThreshold(vec3 col) {
  float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
  float excess = max(luma - 0.56, 0.0);
  float knee = excess * excess / (excess + 0.34);
  return col * (knee / max(luma, 0.0001));
}

void main() {
  vec2 uv = v_texCoord;
  vec2 texel = 1.0 / resolution;

  vec3 acc = softThreshold(texture(worldTex, uv).rgb) * 0.24;
  vec2 o1 = texel * vec2(1.6, 1.1);
  vec2 o2 = texel * vec2(3.4, 2.2);

  acc += softThreshold(texture(worldTex, clamp(uv + vec2( o1.x, 0.0), 0.0, 1.0)).rgb) * 0.11;
  acc += softThreshold(texture(worldTex, clamp(uv + vec2(-o1.x, 0.0), 0.0, 1.0)).rgb) * 0.11;
  acc += softThreshold(texture(worldTex, clamp(uv + vec2(0.0,  o1.y), 0.0, 1.0)).rgb) * 0.10;
  acc += softThreshold(texture(worldTex, clamp(uv + vec2(0.0, -o1.y), 0.0, 1.0)).rgb) * 0.10;

  acc += softThreshold(texture(worldTex, clamp(uv + vec2( o2.x,  o2.y), 0.0, 1.0)).rgb) * 0.085;
  acc += softThreshold(texture(worldTex, clamp(uv + vec2(-o2.x,  o2.y), 0.0, 1.0)).rgb) * 0.085;
  acc += softThreshold(texture(worldTex, clamp(uv + vec2( o2.x, -o2.y), 0.0, 1.0)).rgb) * 0.085;
  acc += softThreshold(texture(worldTex, clamp(uv + vec2(-o2.x, -o2.y), 0.0, 1.0)).rgb) * 0.085;

  fragColor = vec4(acc, 1.0);
}
