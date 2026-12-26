// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    lamps: f32,
    wetness: f32,
    twilight: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var extentTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var group: i32 = i32(floor(pixel.x/80.0));
    var lo: vec2f = (floor(pixel)-vec2f(80.0*f32(group)+40.0,20.0))*0.03125;
    var hi: vec2f = lo+vec2f(0.03125);
    // The outer buckets include rays beyond the nominal field of view.
    if (lo.x < -1.249) { lo.x = -99.0; }
    if (lo.y < -0.624) { lo.y = -99.0; }
    if (hi.x > 1.249) { hi.x = 99.0; }
    if (hi.y > 1.374) { hi.y = 99.0; }
    var mask: vec4f = vec4f(0.0);
    for (var c: i32 = 0; c < 4; c++) {
        var flags: u32 = 0u;
        for (var j: i32 = 0; j < 24; j++) {
            var i: i32 = group*96+c*24+j;
            if (i >= 216) { break; }
            var row: i32 = i/12;
            var span: vec4f = textureLoad(extentTex,vec2i(i-row*12,row),0);
            if (span.z >= lo.x && span.x < hi.x && span.w >= lo.y && span.y < hi.y) {
                flags = flags | (1u << u32(j));
            }
        }
        mask[c] = f32(flags);
    }
    return mask;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
