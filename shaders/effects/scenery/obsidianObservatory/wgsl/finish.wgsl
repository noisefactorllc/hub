// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    orbit: f32,
    track: f32,
    altitude: f32,
    starlight: f32,
    lamps: f32,
    brass: f32,
    polish: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var glowTex: texture_2d<f32>;
@group(0) @binding(3) var<uniform> alpha: f32;
@group(0) @binding(4) var inputTex: texture_2d<f32>;

fn acesFilm(x: vec3f) -> vec3f {
    return clamp((x * (2.51 * x + vec3f(0.03))) / (x * (2.43 * x + vec3f(0.59)) + vec3f(0.14)), vec3f(0.0), vec3f(1.0));
}

fn draw(uv: vec2f) -> vec4f {
    var size: vec2i = vec2i(textureDimensions(glowTex,0));
    var col: vec3f = textureLoad(worldTex,vec2i(uv*uniforms.resolution),0).rgb;
    var spread: vec3f = vec3f(0.0);
    for (var i: i32 = 0; i<12; i++) {
        var a: f32 = f32(i)*2.399963;
        var r: f32 = (0.71+f32(i*i)*0.061)*uniforms.resolution.y/720.0;
        var px: vec2i = clamp(vec2i(uv*vec2f(size)+vec2f(cos(a),sin(a))*r),vec2i(0),size-vec2i(1));
        spread += textureLoad(glowTex,px,0).rgb;
    }
    col += spread*(0.006+0.011*uniforms.lamps);
    col = pow(acesFilm(col*1.08),vec3f(0.454545));
    var luma: f32 = dot(col,vec3f(0.2126,0.7152,0.0722));
    var tint: vec3f = mix(vec3f(0.95,0.97,1.04),vec3f(1.04,0.99,0.92),smoothstep(0.20,0.80,luma));
    return vec4f(clamp(col*mix(vec3f(1.0),tint,0.5+0.35*uniforms.starlight),vec3f(0.0),vec3f(1.0)),1.0);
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
