// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    lanterns: f32,
    sunbeams: f32,
    brass: f32,
    incense: f32,
    glaze: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var stockTex: texture_2d<f32>;

fn stockCell(lane: i32, row: i32) -> vec2i {
    return vec2i(lane+4*(row/1152),row%1152);
}
fn draw(pixel: vec2f) -> vec4f {
    var tile: vec2i = vec2i(pixel);
    var group: i32 = tile.x/64;
    var lo: vec2f = (vec2f(f32(tile.x%64),f32(tile.y%40))-vec2f(32.0,20.0))/24.0;
    var hi: vec2f = lo+vec2f(1.0/24.0);
    if (tile.x%64==0) { lo.x = -100000000.0; }
    if (tile.x%64==63) { hi.x = 100000000.0; }
    if (tile.y%40==0) { lo.y = -100000000.0; }
    if (tile.y%40==39) { hi.y = 100000000.0; }
    var mask: vec4f = vec4f(0.0);
    for (var c: i32 = 0; c<4; c++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<24; j++) {
            var b: vec4f = textureLoad(stockTex,stockCell(2+(tile.y/40)%2,2304*(tile.y/80)+group*96+c*24+j),0);
            if (b.x<=hi.x && b.z>=lo.x && b.y<=hi.y && b.w>=lo.y) { bits = bits | (1u<<u32(j)); }
        }
        mask[c] = f32(bits);
    }
    return mask;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
