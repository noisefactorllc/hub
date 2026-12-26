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
    wind: f32,
    ember: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var boundsTex: texture_2d<f32>;

fn draw(pixel: vec2f) -> vec4f {
    var page: i32 = i32(pixel.x)/96;
    var a: vec2f = (floor(pixel)-vec2f(96.0*f32(page)+48.0,40.0))/32.0;
    var b: vec2f = a+vec2f(0.03125);
    if (a.x< -1.49) { a.x = -100.0; }
    if (a.y< -1.24) { a.y = -100.0; }
    if (b.x>1.49) { b.x = 100.0; }
    if (b.y>1.24) { b.y = 100.0; }
    var masks: vec4f = vec4f(0.0);
    for (var k: i32 = 0; k<4; k++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<24; j++) {
            var box: vec4f = textureLoad(boundsTex,vec2i(0,96*page+24*k+j),0);
            if (a.x<box.z && a.y<box.w && b.x>box.x && b.y>box.y) {
                bits = bits | (1u << u32(j));
            }
        }
        masks[k] = f32(bits);
    }
    return masks;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
