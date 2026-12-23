// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    bloom: f32,
    fracture: f32,
    fissure: f32,
    power: f32,
    current: f32,
    spores: f32,
    focus: f32,
    hue: f32,
    gloss: f32,
    halo: f32,
    trailIntensity: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sceneTex: texture_2d<f32>;

// Gather a compact HDR glow before the wider diffraction pass.
fn draw(uv: vec2f) -> vec4f {
    var dims: vec2i = vec2i(textureDimensions(sceneTex,0));
    var grid: vec2f = uv*vec2f(dims);
    var center: vec2i = vec2i(floor(grid+vec2f(0.5)));
    var sum: vec3f = vec3f(0.0);
    var weight: f32 = 0.0;
    for (var j: i32 = -3; j <= 2; j++) {
        for (var i: i32 = -3; i <= 2; i++) {
            var pos: vec2i = clamp(center+vec2i(i,j),vec2i(0),dims-vec2i(1));
            var c: vec3f = textureLoad(sceneTex,pos,0).rgb;
            var offset: vec2f = vec2f(center+vec2i(i,j))+vec2f(0.5)-grid;
            var r2: f32 = dot(offset,offset);
            var w: f32 = exp(-0.17*r2)*(1.0-smoothstep(5.0,16.0,r2));
            sum += w*max(vec3f(0.0),c-vec3f(0.16));
            weight += w;
        }
    }
    return vec4f(sum/weight,1.0);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
