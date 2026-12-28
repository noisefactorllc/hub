// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    curtain: f32,
    braid: f32,
    power: f32,
    beacon: f32,
    ripples: f32,
    wind: f32,
    snow: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sceneTex: texture_2d<f32>;
@group(0) @binding(2) var glowTex: texture_2d<f32>;
@group(0) @binding(3) var veilTex: texture_2d<f32>;
@group(0) @binding(4) var<uniform> alpha: f32;
@group(0) @binding(5) var inputTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}


fn halo(uv: vec2f) -> vec4f {
    var dims: vec2i = vec2i(textureDimensions(glowTex,0));
    var q: vec2f = uv*vec2f(dims)-vec2f(0.5);
    var base: vec2i = vec2i(floor(q));
    var t: vec2f = fract(q);
    var hi: vec2i = dims-vec2i(1);
    var i: vec2i = clamp(base,vec2i(0),hi);
    var j: vec2i = clamp(base+vec2i(1),vec2i(0),hi);
    return mix(mix(textureLoad(glowTex,i,0),textureLoad(glowTex,vec2i(j.x,i.y),0),t.x),
               mix(textureLoad(glowTex,vec2i(i.x,j.y),0),textureLoad(glowTex,j,0),t.x),t.y);
}

fn flare(uv: vec2f) -> vec4f {
    var dims: vec2i = vec2i(textureDimensions(veilTex,0));
    var q: vec2f = uv*vec2f(dims)-vec2f(0.5);
    var base: vec2i = vec2i(floor(q));
    var t: vec2f = fract(q);
    var hi: vec2i = dims-vec2i(1);
    var i: vec2i = clamp(base,vec2i(0),hi);
    var j: vec2i = clamp(base+vec2i(1),vec2i(0),hi);
    return mix(mix(textureLoad(veilTex,i,0),textureLoad(veilTex,vec2i(j.x,i.y),0),t.x),
               mix(textureLoad(veilTex,vec2i(i.x,j.y),0),textureLoad(veilTex,j,0),t.x),t.y);
}

fn draw(pixel: vec2f) -> vec4f {
    var uv: vec2f = pixel/uniforms.resolution;
    var off: vec2f = uv-vec2f(0.5);
    var direct: vec3f = textureLoad(sceneTex,vec2i(pixel),0).rgb;
    var spill: vec3f = 0.44*halo(uv).rgb+flare(uv).rgb;
    var y: f32 = dot(direct,vec3f(0.23,0.63,0.14));
    var haze: f32 = dot(spill,vec3f(0.23,0.63,0.14));
    var isolate: f32 = y/(y+0.1+2.2*haze);
    var light: vec3f = direct*(0.95+0.29*isolate)+spill*0.331;
    light *= (1.0-0.66*dot(off,off))*vec3f(1.0,0.97,1.06);
    var peak: f32 = max(light.r,max(light.g,light.b));
    var film: vec3f = light*(light+vec3f(0.12))/(light*(light+vec3f(0.57))+vec3f(0.30));
    var chroma: vec3f = light*((peak+0.12)/(peak*(peak+0.57)+0.30));
    var display: vec3f = sqrt(mix(film,chroma,0.25));
    return vec4f(clamp(display+vec3f(0.009*(hashCell(vec2i(pixel))-0.5)),vec3f(0.0),vec3f(1.0)),1.0);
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
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return nmCompositeAlpha(draw(pos.xy), pos.xy); }
