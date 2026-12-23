// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT
struct Uniforms {
  slot0 : vec4f,
  slot1 : vec4f,
  slot2 : vec4f,
};

@group(0) @binding(0) var<uniform> u : Uniforms;
@group(0) @binding(1) var worldSampler : sampler;
@group(0) @binding(2) var worldTex : texture_2d<f32>;

fn softThreshold(col : vec3f) -> vec3f {
  let luma = dot(col, vec3f(0.2126, 0.7152, 0.0722));
  let excess = max(luma - 0.56, 0.0);
  let knee = excess * excess / (excess + 0.34);
  return col * (knee / max(luma, 0.0001));
}

@fragment
fn main(@location(0) uvIn : vec2f) -> @location(0) vec4f {
  let uv = vec2f(uvIn.x, 1.0 - uvIn.y);
  let res = u.slot0.xy;
  let texel = 1.0 / res;

  var acc = softThreshold(textureSample(worldTex, worldSampler, uv).rgb) * 0.24;
  let o1 = texel * vec2f(1.6, 1.1);
  let o2 = texel * vec2f(3.4, 2.2);

  acc += softThreshold(textureSample(worldTex, worldSampler, clamp(uv + vec2f( o1.x, 0.0), vec2f(0.0), vec2f(1.0))).rgb) * 0.11;
  acc += softThreshold(textureSample(worldTex, worldSampler, clamp(uv + vec2f(-o1.x, 0.0), vec2f(0.0), vec2f(1.0))).rgb) * 0.11;
  acc += softThreshold(textureSample(worldTex, worldSampler, clamp(uv + vec2f(0.0,  o1.y), vec2f(0.0), vec2f(1.0))).rgb) * 0.10;
  acc += softThreshold(textureSample(worldTex, worldSampler, clamp(uv + vec2f(0.0, -o1.y), vec2f(0.0), vec2f(1.0))).rgb) * 0.10;

  acc += softThreshold(textureSample(worldTex, worldSampler, clamp(uv + vec2f( o2.x,  o2.y), vec2f(0.0), vec2f(1.0))).rgb) * 0.085;
  acc += softThreshold(textureSample(worldTex, worldSampler, clamp(uv + vec2f(-o2.x,  o2.y), vec2f(0.0), vec2f(1.0))).rgb) * 0.085;
  acc += softThreshold(textureSample(worldTex, worldSampler, clamp(uv + vec2f( o2.x, -o2.y), vec2f(0.0), vec2f(1.0))).rgb) * 0.085;
  acc += softThreshold(textureSample(worldTex, worldSampler, clamp(uv + vec2f(-o2.x, -o2.y), vec2f(0.0), vec2f(1.0))).rgb) * 0.085;

  return vec4f(acc, 1.0);
}
