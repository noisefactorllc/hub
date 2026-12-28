// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    lanterns: f32,
    twilight: f32,
    ripples: f32,
    mist: f32,
    windows: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var glowTex: texture_2d<f32>;
@group(0) @binding(3) var<uniform> alpha: f32;
@group(0) @binding(4) var inputTex: texture_2d<f32>;

fn draw(uv: vec2f) -> vec4f {
    var rgb: vec4f = textureLoad(worldTex,vec2i(uv*vec2f(textureDimensions(worldTex,0))),0);
    var size: vec2f = vec2f(textureDimensions(glowTex,0));
    var xy: vec2f = clamp(uv*size-vec2f(0.5),vec2f(0.0),size-vec2f(1.001));
    var k: vec2i = vec2i(xy);
    var f: vec2f = fract(xy);
    var a: vec3f = mix(textureLoad(glowTex,k,0).rgb,textureLoad(glowTex,k+vec2i(1,0),0).rgb,f.x);
    var b: vec3f = mix(textureLoad(glowTex,k+vec2i(0,1),0).rgb,textureLoad(glowTex,k+vec2i(1),0).rgb,f.x);
    var x: vec3f = rgb.rgb+mix(a,b,f.y)*(0.131+0.232*uniforms.lanterns);
    var y: f32 = dot(x,vec3f(0.231,0.677,0.092));
    x = mix(x,vec3f(y),0.16*smoothstep(1.01,6.1,y));
    var film: vec3f = x*(2.51*x+vec3f(0.03))/(x*(2.43*x+vec3f(0.59))+vec3f(0.14));
    var filmic: vec3f = pow(clamp(film,vec3f(0.0),vec3f(1.0)),vec3f(0.459));
    return vec4f(filmic,1.0);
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
