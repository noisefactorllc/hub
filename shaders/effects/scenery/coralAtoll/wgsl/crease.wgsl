// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    caustics: f32,
    coral: f32,
    clarity: f32,
    surface: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var beamFlux: texture_2d<f32>;

// Measure cross-ridge contrast in the two depth planes. Wrap the
// interior explicitly so the padding tiles with the moving wave field.
fn photons(at: vec2i) -> vec2f {
    var size: vec2i = vec2i(192,288);
    return textureLoad(beamFlux,(at+size-vec2i(1))%size+vec2i(1),0).xy;
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2i = vec2i(pixel);
    var mid: vec2f = photons(p);
    var ridge: vec2f = vec2f(0.0);
    var top: vec2f = vec2f(0.0);
    for (var i: i32 = 0; i < 4; i++) {
        var stepP: vec2i = vec2i(2,0);
        if (i==1) { stepP=vec2i(0,2); }
        if (i==2) { stepP=vec2i(2,2); }
        if (i==3) { stepP=vec2i(-2,2); }
        var a: vec2f = photons(p+stepP);
        var b: vec2f = photons(p-stepP);
        var contrast: vec2f = (mid-0.5*(a+b))/(mid+vec2f(0.31));
        ridge = max(ridge,contrast);
        top = max(top,min(mid-a,mid-b));
    }
    var gain: vec2f = 0.38*mid+1.19*ridge+0.91*sqrt(top);
    return vec4f(mix(gain,mid,0.173),0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
