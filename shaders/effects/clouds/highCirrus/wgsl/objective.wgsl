struct Uniforms {
    fullResolution: vec2f,
    time: f32,
    phase: f32,
    motion: f32,
    focus: f32,
    aperture: f32,
    tilt: f32,
    rack: f32,
    hueRotation: f32,
    alpha: f32,
    lensFlare: f32,
    sunDisc: f32,
    sunPower: f32,
    lighting: f32,
    sunTint: vec3f,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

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

@group(0) @binding(1) var exposureSampler: sampler;
@group(0) @binding(2) var exposureTex: texture_2d<f32>;
@group(0) @binding(3) var inputTex: texture_2d<f32>;
@group(0) @binding(4) var solarTex: texture_2d<f32>;

fn sunAt(uv: vec2f) -> vec4f {
    return textureSampleLevel(solarTex, exposureSampler, uv, 0.0);
}

// Extend the highlight shoulder smoothly above diffuse white.
fn nmHighlight(light: vec3f) -> vec3f {
    var excess: vec3f = max(light - vec3f(1.0), vec3f(0.0));
    return sqrt(vec3f(1.0) + excess * (excess / (vec3f(1.0) + excess))) - vec3f(1.0);
}

fn loadExposure(p: vec2f) -> vec4f {
    return textureSampleLevel(exposureTex, exposureSampler, clamp(p, vec2f(0.5), uniforms.fullResolution - vec2f(0.5)) / uniforms.fullResolution, 0.0);
}

#include "shared/cloudLens.wgsl"

const TAU: f32 = 6.28318530718;

fn cycle() -> f32 {
    if (uniforms.motion == 0.0) { return TAU * fract(uniforms.phase); }
    return TAU * fract(uniforms.time + uniforms.phase);
}

fn defocus(uv: vec2f, z: f32, targetZ: f32) -> f32 {
    var plane: f32 = targetZ + (uniforms.tilt - 0.5) * (uv.x * 0.77 + uv.y * 0.35);
    return smoothstep(0.015, 0.54, abs(z - plane)) * uniforms.aperture * 0.023 * uniforms.fullResolution.y;
}

fn renderAt(coord: vec2f) -> vec4f {
    var uv: vec2f = (2.0 * coord - uniforms.fullResolution) / uniforms.fullResolution.y;
    var sweep: f32 = cycle() + 5.3535;
    var targetZ: f32 = uniforms.focus + 0.23 * uniforms.motion * uniforms.rack * sin(sweep);
    let projected = coord;
    var baseSample: vec4f = cloudReconstruct(projected);
    var radius: f32 = defocus(uv, baseSample.w, targetZ);
    var accum: vec3f = baseSample.rgb;
    var total: f32 = 1.0;
    // Limit defocus bleed where the lens crosses a foreground silhouette.
    var tap: vec2f = vec2f(0.89, 0.45596);
    for (var i: i32 = 0; i < 12; i++) {
        if (radius <= 0.15) { break; }
        var reach: f32 = sqrt((f32(i) + 0.5) / 12.0) * max(1.0, radius);
        var offset: vec2f = tap * reach;
        var sampleAt: vec4f = loadExposure(projected + offset);
        var coc: f32 = defocus(uv + offset * (2.0 / uniforms.fullResolution.y), sampleAt.w, targetZ);
        var d: f32 = sampleAt.w - baseSample.w;
        var cover: f32 = 1.0 - smoothstep(coc - 0.61, coc + 0.61, reach);
        var w: f32 = mix(cover, 1.0, smoothstep(0.0, 0.25, -d) * smoothstep(0.1, 1.0, radius));
        w *= 1.0 - smoothstep(0.08, 0.37, abs(d)) * 0.97;
        accum += w * sampleAt.rgb;
        total += w;
        tap = vec2f(-0.737369 * tap.x - 0.67549 * tap.y, 0.67549 * tap.x - 0.737369 * tap.y);
    }
    var c: vec3f = mix(baseSample.rgb, accum / total, smoothstep(0.15, 1.4, radius));
    c = cloudDevelop(c, coord, vec3f(1.0, 0.661, 0.338), radius, 6.0 * (0.388 + 1.144 * uniforms.lighting) * (1.18 + 0.34 * uniforms.lighting));
    var axis: vec3f = vec3f(0.57735026919);
    var a: f32 = TAU * (uniforms.hueRotation / 360.0);
    var shifted: vec3f = c * cos(a) + cross(axis, c) * sin(a) + axis * dot(axis, c) * (1.0 - cos(a));
    var vignette: f32 = 1.0 / (1.0 + 0.054 * dot(uv, uv));
    if (nmExtendedColor) { return vec4f(nmP3ToWorking(shifted * vignette), 1.0); }
    return vec4f(clamp(shifted * vignette, vec3f(0.0), vec3f(1.0)), 1.0);
}

fn nmCompositeAlpha(layer: vec4f, fragPos: vec2f) -> vec4f {
    let a: f32 = clamp(uniforms.alpha, 0.0, 1.0);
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
