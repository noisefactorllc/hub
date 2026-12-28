// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunlight: f32,
    sunAngle: f32,
    cypress: f32,
    patina: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var glowTex: texture_2d<f32>;
@group(0) @binding(3) var<uniform> alpha: f32;
@group(0) @binding(4) var inputTex: texture_2d<f32>;

fn sampleGlowBilinear(uv: vec2f) -> vec3f {
    var dims: vec2i = vec2i(textureDimensions(glowTex, 0));
    var fDims: vec2f = vec2f(dims);
    var p: vec2f = uv * fDims - vec2f(0.5);
    var i0: vec2i = clamp(vec2i(floor(p)), vec2i(0), dims - vec2i(1));
    var i1: vec2i = clamp(vec2i(floor(p)) + vec2i(1), vec2i(0), dims - vec2i(1));
    var f: vec2f = fract(p);
    var c00: vec3f = textureLoad(glowTex, i0, 0).rgb;
    var c10: vec3f = textureLoad(glowTex, vec2i(i1.x, i0.y), 0).rgb;
    var c01: vec3f = textureLoad(glowTex, vec2i(i0.x, i1.y), 0).rgb;
    var c11: vec3f = textureLoad(glowTex, i1, 0).rgb;
    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

fn acesTone(x: vec3f) -> vec3f {
    return clamp((x * (2.51 * x + vec3f(0.03))) / (x * (2.43 * x + vec3f(0.59)) + vec3f(0.14)), vec3f(0.0), vec3f(1.0));
}

fn draw(pixel: vec2f) -> vec4f {
    var uv: vec2f = pixel/uniforms.resolution;
    var px: vec2f = vec2f(1.0) / max(uniforms.resolution, vec2f(1.0));
    var col: vec3f = textureLoad(worldTex,vec2i(pixel),0).rgb;
    var g0: vec3f = sampleGlowBilinear(uv);
    var g1: vec3f = sampleGlowBilinear(uv + vec2f(px.x * 6.0, px.y * 4.0));
    var g2: vec3f = sampleGlowBilinear(uv - vec2f(px.x * 6.0, px.y * 4.0));
    var g3: vec3f = sampleGlowBilinear(uv + vec2f(-px.x * 6.0, px.y * 4.0));
    var g4: vec3f = sampleGlowBilinear(uv + vec2f(px.x * 6.0, -px.y * 4.0));
    var glow: vec3f = (g0 * 0.40 + (g1 + g2 + g3 + g4) * 0.15);

    col += glow * 0.20;
    col = acesTone(col * 0.59);
    col = pow(max(col, vec3f(0.0)), vec3f(1.0 / 2.2));
    return vec4f(col, 1.0);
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
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return nmCompositeAlpha(draw(pos.xy), pos.xy); }
