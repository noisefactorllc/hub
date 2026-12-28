// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    spray: f32,
    daylight: f32,
    caustics: f32,
    breakers: f32,
    cloudsHigh: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var worldTex: texture_2d<f32>;
@group(0) @binding(2) var<uniform> alpha: f32;
@group(0) @binding(3) var inputTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}
fn expose(c: vec3f) -> vec3f {
    var light: vec3f = max(c,vec3f(0.0));
    var peak: f32 = max(light.r,max(light.g,light.b));
    var y: f32 = dot(light,vec3f(0.24,0.68,0.08));
    var hot: f32 = smoothstep(1.2,6.0,y);
    var x: vec3f = mix(light,vec3f(y),0.26*hot);
    var film: vec3f = x*(x+vec3f(0.046))/(x*(x+vec3f(0.25))+vec3f(0.32));
    var colorGain: vec3f = light*((peak+0.065)/(peak*(peak+0.29)+0.28));
    return sqrt(mix(film,colorGain,0.22-0.17*hot));
}

fn draw(uv: vec2f) -> vec4f {
    var pixel: vec2i = vec2i(uv*vec2f(textureDimensions(worldTex,0)));
    var radiance: vec4f = textureLoad(worldTex,pixel,0);
    var sum: vec3f = radiance.rgb;
    var glare: f32 = smoothstep(0.61,2.31,max(sum.r,max(sum.g,sum.b)));
    if (radiance.a < 11.0) {
        var hi: vec2i = vec2i(textureDimensions(worldTex,0))-vec2i(1);
        var w: f32 = 0.39*uniforms.focus*clamp(1.0-radiance.a*0.113,0.0,1.0);
        var adjacent: vec3f = textureLoad(worldTex,min(hi,pixel+vec2i(1,0)),0).rgb;
        adjacent += textureLoad(worldTex,min(hi,pixel+vec2i(0,1)),0).rgb;
        adjacent += textureLoad(worldTex,max(vec2i(0),pixel-vec2i(1,0)),0).rgb;
        adjacent += textureLoad(worldTex,max(vec2i(0),pixel-vec2i(0,1)),0).rgb;
        sum = mix(sum,0.25*adjacent,w*(1.0+0.31*glare));
    }
    var grain: f32 = (hashCell(vec2i(vec2f(pixel)))-0.5)*0.009;
    return vec4f(clamp(expose(sum*(0.184+0.576*uniforms.daylight))+vec3f(grain),vec3f(0.0),vec3f(1.0)),1.0);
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
