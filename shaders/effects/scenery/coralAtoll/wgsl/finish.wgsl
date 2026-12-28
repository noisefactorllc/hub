// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    caustics: f32,
    coral: f32,
    clarity: f32,
    surface: f32,
    _pad0: f32,
};

@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var glowSampler: sampler;
@group(0) @binding(3) var glowTex: texture_2d<f32>;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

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

fn acesFilm(x: vec3f) -> vec3f {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3f(0.0), vec3f(1.0));
}


fn resolveWorld(uv: vec2f) -> vec3f {
    var dims: vec2f = vec2f(textureDimensions(worldTex,0));
    var p: vec2f = clamp(uv*dims-vec2f(0.5),vec2f(0.0),dims-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var w: vec2f = mix(f,f*f*(vec2f(3.0)-2.0*f),0.48);
    var lo: vec3f = mix(textureLoad(worldTex,a,0).rgb,textureLoad(worldTex,a+vec2i(1,0),0).rgb,w.x);
    var hi: vec3f = mix(textureLoad(worldTex,a+vec2i(0,1),0).rgb,textureLoad(worldTex,a+vec2i(1),0).rgb,w.x);
    return mix(lo,hi,w.y);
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
    var col = resolveWorld(uv);
    let g0 = textureSample(glowTex, glowSampler, uv).rgb;
    let g1 = 0.25 * (
        textureSample(glowTex, glowSampler, clamp(uv + vec2f(px.x * 2.4, 0.0), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv - vec2f(px.x * 2.4, 0.0), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv + vec2f(0.0, px.y * 2.4), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv - vec2f(0.0, px.y * 2.4), vec2f(0.001), vec2f(0.999))).rgb
    );
    col += (0.55 * g0 + 0.45 * g1) * mix(0.16, 0.30, clamp(uniforms.sunbeams, 0.0, 1.0));
    let peak = max(col.r, max(col.g, col.b));
    let excess = max(0.0, peak - 0.508);
    col *= (0.508 + excess / (1.0 + 2.57 * excess)) / max(peak, 0.508);
    col = acesFilm(col * 1.04);
    col = pow(max(col, vec3f(0.0)), vec3f(1.0 / 2.2));
    let luma = dot(col, vec3f(0.2126, 0.7152, 0.0722));
    let tint = mix(vec3f(0.92, 1.00, 1.06), vec3f(1.02, 1.03, 0.98), smoothstep(0.20, 0.82, luma));
    col = clamp(col * mix(vec3f(1.0), tint, 0.25 + 0.30 * clamp(uniforms.clarity, 0.0, 1.0)), vec3f(0.0), vec3f(1.0));
    if (nmExtendedColor) { col = nmP3ToWorking(col); }
    return nmCompositeAlpha(vec4f(col, 1.0), position.xy);
}
