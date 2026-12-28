// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT
struct Uniforms {
  slot0 : vec4f,
  slot1 : vec4f,
  slot2 : vec4f,
};

@group(0) @binding(0) var<uniform> u : Uniforms;
@group(0) @binding(1) var worldTex : texture_2d<f32>;
@group(0) @binding(2) var glowTex : texture_2d<f32>;
@group(0) @binding(3) var<uniform> alpha: f32;
@group(0) @binding(4) var inputTex: texture_2d<f32>;

fn sampleBilinearWorld(uv : vec2f) -> vec3f {
  let dims = vec2f(textureDimensions(worldTex, 0));
  let q = clamp(uv * dims - vec2f(0.5), vec2f(0.0), dims - vec2f(1.001));
  let lo = vec2i(q);
  let f = fract(q);
  let c00 = textureLoad(worldTex, lo, 0).rgb;
  let c10 = textureLoad(worldTex, lo + vec2i(1, 0), 0).rgb;
  let c01 = textureLoad(worldTex, lo + vec2i(0, 1), 0).rgb;
  let c11 = textureLoad(worldTex, lo + vec2i(1, 1), 0).rgb;
  return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

fn sampleBilinearGlow(uv : vec2f) -> vec3f {
  let dims = vec2f(textureDimensions(glowTex, 0));
  let q = clamp(uv * dims - vec2f(0.5), vec2f(0.0), dims - vec2f(1.001));
  let lo = vec2i(q);
  let f = fract(q);
  let c00 = textureLoad(glowTex, lo, 0).rgb;
  let c10 = textureLoad(glowTex, lo + vec2i(1, 0), 0).rgb;
  let c01 = textureLoad(glowTex, lo + vec2i(0, 1), 0).rgb;
  let c11 = textureLoad(glowTex, lo + vec2i(1, 1), 0).rgb;
  return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

fn toneMapACES(x : vec3f) -> vec3f {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3f(0.0), vec3f(1.0));
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@location(0) uvIn : vec2f, @builtin(position) position: vec4f) -> @location(0) vec4f {
  let uv = vec2f(uvIn.x, 1.0 - uvIn.y);
  let res = max(u.slot0.xy, vec2f(1.0));
  let sunbeams = u.slot1.y;
  let warmth = u.slot2.z;
  let texel = 1.0 / res;

  var col = sampleBilinearWorld(uv);
  var glw = sampleBilinearGlow(uv) * 0.44;
  glw += sampleBilinearGlow(clamp(uv + vec2f( texel.x * 2.4, 0.0), vec2f(0.001), vec2f(0.999))) * 0.14;
  glw += sampleBilinearGlow(clamp(uv + vec2f(-texel.x * 2.4, 0.0), vec2f(0.001), vec2f(0.999))) * 0.14;
  glw += sampleBilinearGlow(clamp(uv + vec2f(0.0,  texel.y * 2.0), vec2f(0.001), vec2f(0.999))) * 0.14;
  glw += sampleBilinearGlow(clamp(uv + vec2f(0.0, -texel.y * 2.0), vec2f(0.001), vec2f(0.999))) * 0.14;

  let haloGain = mix(0.24, 0.46, sunbeams);
  col += glw * haloGain;

  let wGain = mix(0.88, 1.18, warmth);
  col *= vec3f(wGain, mix(0.95, 1.06, warmth), mix(1.06, 0.92, warmth));

  col = toneMapACES(col);
  let centered = uv - vec2f(0.5);
  let vig = 1.0 - dot(centered, centered) * 0.24;
  col *= clamp(vig, 0.80, 1.0);

  col = pow(clamp(col, vec3f(0.0), vec3f(1.0)), vec3f(1.0 / 2.2));
  return nmCompositeAlpha(vec4f(col, 1.0), position.xy);
}
