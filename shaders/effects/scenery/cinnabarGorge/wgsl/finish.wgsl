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
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    sunbeam: f32,
    bounce: f32,
    strata: f32,
    dust: f32,
    shadows: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var glowTex: texture_2d<f32>;
@group(0) @binding(3) var<uniform> alpha: f32;
@group(0) @binding(4) var inputTex: texture_2d<f32>;

fn worldAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(worldTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(worldTex,i,0),textureLoad(worldTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(worldTex,i+vec2i(0,1),0),textureLoad(worldTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn glowAt(uv: vec2f) -> vec4f {
    var size: vec2f = vec2f(textureDimensions(glowTex,0));
    var p: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var i: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var a: vec4f = mix(textureLoad(glowTex,i,0),textureLoad(glowTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(glowTex,i+vec2i(0,1),0),textureLoad(glowTex,i+vec2i(1,1),0),f.x);
    return mix(a,b,f.y);
}
fn acesFilm(x: vec3f) -> vec3f {
    return clamp((x * (2.51 * x + vec3f(0.03))) / (x * (2.43 * x + vec3f(0.59)) + vec3f(0.14)), vec3f(0.0), vec3f(1.0));
}

fn draw(uv: vec2f) -> vec4f {
    var px: vec2f = vec2f(1.0) / max(uniforms.resolution * 0.5, vec2f(1.0));
    var col: vec3f = worldAt(uv).rgb;
    var g0: vec3f = glowAt(uv).rgb;
    var g1: vec3f = 0.25 * (
        glowAt(clamp(uv + vec2f(px.x * 2.4, 0.0), vec2f(0.001), vec2f(0.999))).rgb +
        glowAt(clamp(uv - vec2f(px.x * 2.4, 0.0), vec2f(0.001), vec2f(0.999))).rgb +
        glowAt(clamp(uv + vec2f(0.0, px.y * 2.4), vec2f(0.001), vec2f(0.999))).rgb +
        glowAt(clamp(uv - vec2f(0.0, px.y * 2.4), vec2f(0.001), vec2f(0.999))).rgb
    );
    col += (0.55 * g0 + 0.45 * g1) * mix(0.22, 0.42, clamp(uniforms.sunbeam, 0.0, 1.0));
    col = acesFilm(col * 1.06);
    col = pow(max(col, vec3f(0.0)), vec3f(1.0 / 2.2));
    var luma: f32 = dot(col, vec3f(0.2126, 0.7152, 0.0722));
    var tint: vec3f = mix(vec3f(0.96, 0.94, 1.06), vec3f(1.06, 0.99, 0.91), smoothstep(0.16, 0.78, luma));
    col = clamp(col * mix(vec3f(1.0), tint, 0.35 + 0.35 * clamp(uniforms.shadows, 0.0, 1.0)), vec3f(0.0), vec3f(1.0));
    if (nmExtendedColor) { return vec4f(nmP3ToWorking(col), 1.0); }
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
fn main(@location(0) uv: vec2f, @builtin(position) position: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(draw(vec2f(uv.x,1.0-uv.y)), position.xy);
}
