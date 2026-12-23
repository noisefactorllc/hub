// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    drift: f32,
    altitude: f32,
    sunbeam: f32,
    clarity: f32,
    caustics: f32,
    ripples: f32,
    foliage: f32,
    mist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var beamTex: texture_2d<f32>;

// Sum overlapping refracted bundles at two depths. A finite solar disk
// and the receiver footprint keep the focal ridges from diverging.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(1.0))/4.0;
    // A deeper receiver sees a wider footprint. Fade both integration
    // boundaries before a pencil can leave the gather on a cell crossing.
    var startCell: vec2i = vec2i(floor(p))+vec2i(48,72);
    var point: vec2f = fract(p)-vec2f(0.5);
    var level0: f32 = 0.0;
    for (var j: i32 = 0; j<81; j++) {
        var shift: vec2i = vec2i(j%9,j/9)-vec2i(4);
        var at: vec2i = startCell+shift;
        var ij: vec2i = vec2i(at.x%48,at.y%72+0);
        var focal: vec4f = textureLoad(beamTex,ij,0);
        var q: vec2f = point-vec2f(shift);
        var d: vec2f = q-focal.xy;
        var r2: f32 = dot(d,d);
        if (r2>14.44) { continue; }
        var form: vec3f = textureLoad(beamTex,ij+vec2i(48,0),0).xyz;
        var w: f32 = dot(form,vec3f(d.x*d.x,d.x*d.y,d.y*d.y));
        var edge: f32 = 1.0-smoothstep(3.5,4.5,max(abs(q.x),abs(q.y)));
        level0 += focal.z*exp(w)*edge*(1.0-smoothstep(8.41,14.44,r2));
    }
    var level1: f32 = 0.0;
    for (var j: i32 = 0; j<121; j++) {
        var shift: vec2i = vec2i(j%11,j/11)-vec2i(5);
        var at: vec2i = startCell+shift;
        var ij: vec2i = vec2i(at.x%48,at.y%72+72);
        var focal: vec4f = textureLoad(beamTex,ij,0);
        var q: vec2f = point-vec2f(shift);
        var d: vec2f = q-focal.xy;
        var r2: f32 = dot(d,d);
        if (r2>14.44) { continue; }
        var form: vec3f = textureLoad(beamTex,ij+vec2i(48,0),0).xyz;
        var w: f32 = dot(form,vec3f(d.x*d.x,d.x*d.y,d.y*d.y));
        var edge: f32 = 1.0-smoothstep(4.5,5.5,max(abs(q.x),abs(q.y)));
        level1 += focal.z*exp(w)*edge*(1.0-smoothstep(8.41,14.44,r2));
    }
    return vec4f(level0,level1,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
