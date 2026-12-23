// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    veil: f32,
    motes: f32,
    focus: f32,
    pitch: f32,
    heat: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var landTex: texture_2d<f32>;

// Filter vent temperature and mean elevation over a neighbourhood of the
// shared terrain. Preserve a lateral flux gradient for reflected firelight.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(128.0,68.0))*0.192;
    var tailZ: f32 = max(0.0,p.y-16.0);
    var v: f32 = min(16.0,p.y)+2.0*tailZ/(1.0+sqrt(1.0+1.28*tailZ));
    var spread: f32 = 1.0+0.063*max(0.0,p.y-9.0);
    var u: f32 = p.x/spread;
    var behind: f32 = max(0.0,-p.y-3.0);
    var lateral: f32 = max(0.0,abs(u)-13.0);
    if (behind>0.0) { v = -3.0-2.0*behind/(1.0+sqrt(1.0+4.16*behind)); }
    if (lateral>0.0) { u = sign(u)*(13.0+2.0*lateral/(1.0+sqrt(1.0+3.84*lateral))); }
    var uv: vec2f = vec2f(u,v)/0.076+vec2f(319.5,61.5);
    var shape: vec2f = vec2f(1.0/spread,inverseSqrt(1.0+1.28*tailZ));
    shape /= sqrt(vec2f(1.0+3.84*lateral,1.0+4.16*behind));
    var sum: vec4f = vec4f(0.0);
    for (var j: i32 = 0; j < 18; j++) {
        var a: f32 = f32(j)*2.399963;
        var delta: vec2f = vec2f(cos(a),sin(a));
        var radius: f32 = 1.1+f32(j)*0.72;
        var at: vec2i = vec2i(clamp(uv+delta*radius*shape+vec2f(0.5),vec2f(0.0,-128.0),vec2f(639.0,511.0)))+vec2i(0,128);
        var land: vec2f = textureLoad(landTex,at,0).rg;
        sum += vec4f(land,land.y*delta);
    }
    return sum/18.0;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
