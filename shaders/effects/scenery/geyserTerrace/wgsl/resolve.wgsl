// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    steam: f32,
    minerals: f32,
    turquoise: f32,
    sunlight: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;
@group(0) @binding(2) var hazeTex: texture_2d<f32>;

// Integrate radiance and transmittance separately from the crisp
// geometry. Use the sampled depths to reject taps across a raised rim.
fn draw(uv: vec2f) -> vec4f {
    var size: vec2i = vec2i(textureDimensions(landTex,0));
    var low: vec2i = vec2i(textureDimensions(hazeTex,0));
    var idx: vec2i = clamp(vec2i(uv*vec2f(size)),vec2i(0),size-vec2i(1));
    var surface: vec4f = textureLoad(landTex,idx,0);
    if (surface.a <= 3.4) { return surface; }
    var q: vec2f = uv*vec2f(low)-vec2f(0.5);
    var f: vec2f = fract(q);
    var depth: f32 = min(surface.a,28.1);
    var sum: vec4f = vec4f(0.0);
    var weight: f32 = 0.0;
    for (var j: i32 = 0; j < 2; j++) {
        for (var i: i32 = 0; i < 2; i++) {
            var at: vec2i = clamp(vec2i(floor(q))+vec2i(i,j),vec2i(0),low-vec2i(1));
            var src: vec2f = (vec2f(at)+vec2f(0.5))*vec2f(size)/vec2f(low);
            var id: vec2i = min(vec2i(src+vec2f(0.0008)),size-vec2i(1));
            var z: f32 = min(textureLoad(landTex,id,0).a,28.1);
            var s: f32 = (depth-z)/max(0.24,depth*0.13);
            var k: vec2f = vec2f(1.0)-abs(vec2f(f32(i),f32(j))-f);
            var w: f32 = k.x*k.y/(1.0+s*s);
            sum += textureLoad(hazeTex,at,0)*w;
            weight += w;
        }
    }
    var veil: vec4f = sum/max(0.000001,weight);
    var coverage: f32 = smoothstep(0.002,0.043,weight);
    var result: vec3f = mix(surface.rgb,veil.rgb+veil.a*surface.rgb,coverage);
    return vec4f(result,surface.a);
}

@fragment
fn main(@location(0) uv: vec2f) -> @location(0) vec4f {
    return draw(vec2f(uv.x,1.0-uv.y));
}
