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

@group(0) @binding(0) var<uniform> fullResolution: vec2f;
@group(0) @binding(1) var<uniform> time: f32;
@group(0) @binding(2) var<uniform> phase: f32;
@group(0) @binding(3) var<uniform> motion: f32;
@group(0) @binding(4) var<uniform> focus: f32;
@group(0) @binding(5) var<uniform> aperture: f32;
@group(0) @binding(6) var<uniform> tilt: f32;
@group(0) @binding(7) var<uniform> rack: f32;
@group(0) @binding(8) var<uniform> hueRotation: f32;
@group(0) @binding(9) var exposureSampler: sampler;
@group(0) @binding(10) var exposureTex: texture_2d<f32>;
@group(0) @binding(11) var<uniform> alpha: f32;
@group(0) @binding(12) var inputTex: texture_2d<f32>;

fn loadExposure(p: vec2f) -> vec4f {
    return textureSampleLevel(exposureTex, exposureSampler, clamp(p, vec2f(0.5), fullResolution - vec2f(0.5)) / fullResolution, 0.0);
}

const TAU: f32 = 6.28318530718;

#include "shared/abstractLens.wgsl"

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(alpha, 0.0, 1.0);
    if (a >= 1.0 && layer.a >= 1.0) { return layer; }
    let base: vec4f = textureLoad(inputTex, clamp(vec2i(fragPos), vec2i(0), vec2i(textureDimensions(inputTex, 0)) - vec2i(1)), 0);
    if (a <= 0.0) { return base; }
    let src: vec4f = select(layer * a, layer, a >= 1.0);
    return src + base * (1.0 - src.a);
}

@fragment
fn main(@builtin(position) position: vec4f) -> @location(0) vec4f {
    return nmCompositeAlpha(renderAt(position.xy), position.xy);
}
