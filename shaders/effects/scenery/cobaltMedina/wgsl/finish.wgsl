// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    stroll: f32,
    altitude: f32,
    lanterns: f32,
    cobalt: f32,
    wetness: f32,
    twilight: f32,
    foliage: f32,
    _pad0: f32,
};

@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldSampler: sampler;
@group(0) @binding(2) var worldTex: texture_2d<f32>;
@group(0) @binding(3) var glowSampler: sampler;
@group(0) @binding(4) var glowTex: texture_2d<f32>;
@group(0) @binding(5) var<uniform> alpha: f32;
@group(0) @binding(6) var inputTex: texture_2d<f32>;

fn acesFilm(x: vec3f) -> vec3f {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3f(0.0), vec3f(1.0));
}


// Opposing depth slopes cancel on a flat facade and accumulate in
// reveals, under tiled eaves and where pottery meets stone.
fn obscurance(uv: vec2f, depth: f32) -> f32 {
    var sum: f32 = 0.0;
    var r: f32 = clamp(0.079*min(uniforms.resolution.x*1.32,uniforms.resolution.y)/max(0.21,depth),2.0,22.0);
    var spoke: vec2f = vec2f(0.942,0.335);
    for (var j: i32 = 0; j<8; j++) {
        var pixels: f32 = 1.0+r*(0.089+0.11*f32(j));
        var span: vec2f = floor(spoke*pixels+vec2f(0.5));
        var shift: vec2f = span/uniforms.resolution;
        var a: f32 = textureSampleLevel(worldTex,worldSampler,uv-shift,0.0).a;
        var b: f32 = textureSampleLevel(worldTex,worldSampler,uv+shift,0.0).a;
        var delta: vec2f = vec2f(depth)-vec2f(a,b);
        var len: f32 = depth*length(span)/min(uniforms.resolution.x*1.32,uniforms.resolution.y);
        var slope: vec2f = delta*inverseSqrt(delta*delta+vec2f(1.31*len*len+0.000003));
        var weight: vec2f = vec2f(1.0)-smoothstep(vec2f(0.097),vec2f(0.49),abs(delta));
        var factor: f32 = slope.x*weight.x+slope.y*weight.y;
        sum += clamp(factor-0.11,0.0,1.71);
        spoke = vec2f(0.36236*spoke.x-0.93204*spoke.y,0.93204*spoke.x+0.36236*spoke.y);
    }
    return exp(-sum*0.094);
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
    let surface = textureSample(worldTex, worldSampler, uv);
    var col = surface.rgb*obscurance(uv,surface.a);
    let g0 = textureSample(glowTex, glowSampler, uv).rgb;
    let g1 = 0.25 * (
        textureSample(glowTex, glowSampler, clamp(uv + vec2f(px.x * 2.4, 0.0), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv - vec2f(px.x * 2.4, 0.0), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv + vec2f(0.0, px.y * 2.4), vec2f(0.001), vec2f(0.999))).rgb +
        textureSample(glowTex, glowSampler, clamp(uv - vec2f(0.0, px.y * 2.4), vec2f(0.001), vec2f(0.999))).rgb
    );
    col += (0.55 * g0 + 0.45 * g1) * mix(0.24, 0.44, clamp(uniforms.lanterns, 0.0, 1.0));
    col = acesFilm(col * 1.08);
    col = pow(max(col, vec3f(0.0)), vec3f(1.0 / 2.2));
    let luma = dot(col, vec3f(0.2126, 0.7152, 0.0722));
    let tint = mix(vec3f(0.93, 0.96, 1.06), vec3f(1.05, 0.99, 0.90), smoothstep(0.18, 0.80, luma));
    col = clamp(col * mix(vec3f(1.0), tint, 0.42 + 0.32 * clamp(uniforms.cobalt, 0.0, 1.0)), vec3f(0.0), vec3f(1.0));
    return nmCompositeAlpha(vec4f(col, 1.0), position.xy);
}
