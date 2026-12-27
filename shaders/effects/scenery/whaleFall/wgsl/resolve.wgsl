// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    erosion: f32,
    vents: f32,
    current: f32,
    plumes: f32,
    sunlight: f32,
    focus: f32,
    snow: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var reliefTex: texture_2d<f32>;

// Reconstruct radiance in pixel centers without interpolating the depth
// used for individual snow flurries. Preserve small high-contrast flecks.
fn draw(uv: vec2f) -> vec4f {
    var dims: vec2i = vec2i(textureDimensions(reliefTex,0));
    var p: vec2f = clamp(uv*vec2f(dims)-vec2f(0.5),vec2f(0.0),vec2f(dims)-vec2f(1.001));
    var a: vec2i = vec2i(floor(p));
    var f: vec2f = fract(p);
    var ll: vec4f = textureLoad(reliefTex,a,0);
    var lr: vec4f = textureLoad(reliefTex,a+vec2i(1,0),0);
    var ul: vec4f = textureLoad(reliefTex,a+vec2i(0,1),0);
    var ur: vec4f = textureLoad(reliefTex,a+vec2i(1),0);
    var nearRow: f32 = mix(ll.w,lr.w,step(0.5,f.x));
    var farRow: f32 = mix(ul.w,ur.w,step(0.5,f.x));
    var depth: f32 = mix(nearRow,farRow,step(0.5,f.y));
    var w: vec2f = mix(f,f*f*(vec2f(3.0)-2.0*f),0.37);
    var color: vec3f = mix(mix(ll.rgb,lr.rgb,w.x),mix(ul.rgb,ur.rgb,w.x),w.y);
    return vec4f(color,depth);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
