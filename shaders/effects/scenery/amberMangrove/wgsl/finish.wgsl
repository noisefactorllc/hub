// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    canopy: f32,
    ripples: f32,
    mist: f32,
    tannin: f32,
    _pad0: f32,
};

@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var glowTex: texture_2d<f32>;
@group(0) @binding(3) var<uniform> alpha: f32;
@group(0) @binding(4) var inputTex: texture_2d<f32>;

fn sampleBilinearWorld(uv: vec2f) -> vec3f {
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

fn sampleBilinearGlow(uv: vec2f) -> vec3f {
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

fn acesFilm(x: vec3f) -> vec3f {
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
fn main(@location(0) uvIn: vec2f, @builtin(position) position: vec4f) -> @location(0) vec4f {
    let uv = vec2f(uvIn.x, 1.0 - uvIn.y);
    let px = 1.0 / max(uniforms.resolution * 0.5, vec2f(1.0));
    var col = sampleBilinearWorld(uv);
    let g0 = sampleBilinearGlow(uv);
    let g1 = 0.25 * (
        sampleBilinearGlow(clamp(uv + vec2f(px.x * 2.4, 0.0), vec2f(0.001), vec2f(0.999))) +
        sampleBilinearGlow(clamp(uv - vec2f(px.x * 2.4, 0.0), vec2f(0.001), vec2f(0.999))) +
        sampleBilinearGlow(clamp(uv + vec2f(0.0, px.y * 2.4), vec2f(0.001), vec2f(0.999))) +
        sampleBilinearGlow(clamp(uv - vec2f(0.0, px.y * 2.4), vec2f(0.001), vec2f(0.999)))
    );
    col += (0.55 * g0 + 0.45 * g1) * mix(0.18, 0.30, clamp(uniforms.sunbeams, 0.0, 1.0));
    col = acesFilm(col * 0.96);
    col = pow(max(col, vec3f(0.0)), vec3f(1.0 / 2.2));
    let luma = dot(col, vec3f(0.2126, 0.7152, 0.0722));
    let tint = mix(vec3f(0.96, 0.95, 0.90), vec3f(0.99, 0.97, 0.86), smoothstep(0.18, 0.80, luma));
    col = clamp(col * mix(vec3f(1.0), tint, 0.35 + 0.35 * clamp(uniforms.tannin, 0.0, 1.0)), vec3f(0.0), vec3f(1.0));
    return nmCompositeAlpha(vec4f(col, 1.0), position.xy);
}
