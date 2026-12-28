// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

const nmExtendedColor: bool = false;

// Linear Display P3 to linear sRGB (D65).
fn nmP3Linear(c: vec3f) -> vec3f {
    return vec3f(dot(c.rg, vec2f(1.22493995, -0.224940095)),
                dot(c.rg, vec2f(-0.042056822, 1.04205693)),
                dot(c, vec3f(-0.019637657, -0.078635984, 1.09827363)));
}

// Keep the authored primaries through the optics, then return signed, encoded sRGB.
fn nmP3ToWorking(c: vec3f) -> vec3f {
    var m: vec3f = abs(c);
    var decoded: vec3f = sign(c) * select(pow((m + vec3f(0.055)) / 1.055, vec3f(2.4)), m / 12.92, m <= vec3f(0.04045));
    var rgb: vec3f = nmP3Linear(decoded);
    m = abs(rgb);
    return sign(rgb) * select(1.055 * pow(m, vec3f(1.0 / 2.4)) - vec3f(0.055), m * 12.92, m <= vec3f(0.0031308));
}

struct Uniforms {
    resolution : vec2f,
    time : f32,
    travel : f32,
    drift : f32,
    altitude : f32,
    icebergs : f32,
    glacierBlue : f32,
    ripples : f32,
    twilight : f32,
    warmth : f32,
    _pad : f32,
};

@group(0) @binding(0) var<uniform> uniforms : Uniforms;
@group(0) @binding(1) var worldSampler : sampler;
@group(0) @binding(2) var worldTex : texture_2d<f32>;
@group(0) @binding(3) var glowSampler : sampler;
@group(0) @binding(4) var glowTex : texture_2d<f32>;
@group(0) @binding(5) var<uniform> alpha: f32;
@group(0) @binding(6) var inputTex: texture_2d<f32>;

fn sampleBilinearWorld(uv : vec2f) -> vec3f {
    let dims = vec2f(textureDimensions(worldTex, 0));
    let q = clamp(uv * dims - vec2f(0.5), vec2f(0.0), dims - vec2f(1.0));
    let lo = vec2i(q);
    let hi = min(lo + vec2i(1), vec2i(dims) - vec2i(1));
    let f = fract(q);
    let c00 = textureLoad(worldTex, lo, 0).rgb;
    let c10 = textureLoad(worldTex, vec2i(hi.x, lo.y), 0).rgb;
    let c01 = textureLoad(worldTex, vec2i(lo.x, hi.y), 0).rgb;
    let c11 = textureLoad(worldTex, vec2i(hi.x, hi.y), 0).rgb;
    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

fn sampleBilinearGlow(uv : vec2f) -> vec3f {
    let dims = vec2f(textureDimensions(glowTex, 0));
    let q = clamp(uv * dims - vec2f(0.5), vec2f(0.0), dims - vec2f(1.0));
    let lo = vec2i(q);
    let hi = min(lo + vec2i(1), vec2i(dims) - vec2i(1));
    let f = fract(q);
    let c00 = textureLoad(glowTex, lo, 0).rgb;
    let c10 = textureLoad(glowTex, vec2i(hi.x, lo.y), 0).rgb;
    let c01 = textureLoad(glowTex, vec2i(lo.x, hi.y), 0).rgb;
    let c11 = textureLoad(glowTex, vec2i(hi.x, hi.y), 0).rgb;
    return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

fn acesTone(x : vec3f) -> vec3f {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3f(0.0), vec3f(1.0));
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
    let px = 1.0 / max(uniforms.resolution, vec2f(1.0));
    var col = sampleBilinearWorld(uv);
    let g0 = sampleBilinearGlow(uv);
    let g1 = sampleBilinearGlow(clamp(uv + vec2f(px.x * 5.0, px.y * 3.5), vec2f(0.001), vec2f(0.999)));
    let g2 = sampleBilinearGlow(clamp(uv - vec2f(px.x * 5.0, px.y * 3.5), vec2f(0.001), vec2f(0.999)));
    let g3 = sampleBilinearGlow(clamp(uv + vec2f(-px.x * 5.0, px.y * 3.5), vec2f(0.001), vec2f(0.999)));
    let g4 = sampleBilinearGlow(clamp(uv + vec2f(px.x * 5.0, -px.y * 3.5), vec2f(0.001), vec2f(0.999)));
    let glow = g0 * 0.40 + (g1 + g2 + g3 + g4) * 0.15;

    col += glow * mix(0.14, 0.28, clamp(uniforms.twilight, 0.0, 1.0));
    let w = clamp(uniforms.warmth, 0.0, 1.0);
    col *= vec3f(mix(0.92, 1.08, w), mix(0.97, 1.01, w), mix(1.08, 0.90, w));
    let peak = max(col.r, max(col.g, col.b));
    let excess = max(0.0, peak - 0.619);
    col *= (0.619 + excess / (1.0 + 1.617 * excess)) / max(peak, 0.619);
    col = acesTone(col * 0.96);
    col = pow(max(col, vec3f(0.0)), vec3f(1.0 / 2.2));
    if (nmExtendedColor) { return nmCompositeAlpha(vec4f(nmP3ToWorking(col), 1.0), position.xy); }
    return nmCompositeAlpha(vec4f(col, 1.0), position.xy);
}
