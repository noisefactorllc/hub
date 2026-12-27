// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    pulse: f32,
    tide: f32,
    radiance: f32,
    sunlight: f32,
    coral: f32,
    particles: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var beamTex: texture_2d<f32>;
@group(0) @binding(2) var pencilTex: texture_2d<f32>;

// The near and deep receiver planes use the same refracted conics.
// Only expand pencils that can illuminate this tile.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(1.0))/5.0;
    var origin: vec2i = vec2i(floor(p))+vec2i(48,72);
    var tile: vec2i = vec2i(origin.x%48,origin.y%72);
    var point: vec2f = fract(p)-vec2f(0.5);
    var sum: vec2f = vec2f(0.0);
    for (var g: i32 = 0; g<4; g++) {
        var field: vec4f = textureLoad(pencilTex,tile+vec2i(0,72*g),0);
        var layer: i32 = min(1,g);
        var start: i32 = max(0,g-1)*84;
        var width: i32 = 9+6*layer;
        var border: f32 = f32(width)*0.5;
        for (var k: i32 = 0; k<4; k++) {
            var bits: u32 = u32(field[k]);
            for (var j: i32 = 0; j<21; j++) {
                if (bits==0u) { break; }
                var low: u32 = bits&(0u-bits);
                var index: i32 = start+21*k+i32(bitcast<u32>(f32(low))>>23u)-127;
                bits = bits&(bits-1u);
                var shift: vec2i = vec2i(index%width,index/width)-vec2i(width/2);
                var at: vec2i = origin+shift;
                var ij: vec2i = vec2i(at.x%48,at.y%72+72*layer);
                var focal: vec4f = textureLoad(beamTex,ij,0);
                var q: vec2f = point-vec2f(shift);
                var v: vec2f = q-focal.xy;
                var r2: f32 = dot(v,v);
                if (r2>14.44) { continue; }
                var form: vec3f = textureLoad(beamTex,ij+vec2i(48,0),0).xyz;
                var w: f32 = dot(form,vec3f(v.x*v.x,v.x*v.y,v.y*v.y));
                var edge: f32 = 1.0-smoothstep(border-1.0,border,max(abs(q.x),abs(q.y)));
                sum[layer] += focal.z*exp(w)*edge*(1.0-smoothstep(8.41,14.44,r2));
            }
        }
    }
    return vec4f(sum,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
