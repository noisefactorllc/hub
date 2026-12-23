// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    canopy: f32,
    sunbeams: f32,
    leaves: f32,
    mist: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var spanTex: texture_2d<f32>;
@group(0) @binding(2) var planeTex: texture_2d<f32>;

// Intersect the precomputed row and column coverage for each tile.
fn draw(pixel: vec2f) -> vec4f {
    var groupId: i32 = i32(pixel.x)/64+24*(i32(pixel.y)/44);
    var x: i32 = i32(pixel.x)%64;
    var y: i32 = i32(pixel.y)%44;
    var columns: vec4f = textureLoad(spanTex,vec2i(x,groupId),0);
    var rows: vec4f = textureLoad(spanTex,vec2i(y+64,groupId),0);
    var bits: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i<4; i++) {
        bits[i] = f32(u32(columns[i]) & u32(rows[i]));
    }
    // Outer bins also collect rays beyond the nominal film on very
    // wide or tall canvases. Their rectangular bounds are sufficient.
    if (x==0 || x==63 || y==0 || y==43) { return bits; }
    var center: vec2f = vec2f(f32(x)-31.5,f32(y)-21.5);
    for (var k: i32 = 0; k<4; k++) {
        var mask: u32 = u32(bits[k]);
        var keep: u32 = 0u;
        for (var j: i32 = 0; j<16; j++) {
            if (mask==0u) { break; }
            var bit: u32 = mask & (~mask+1u);
            var index: i32 = i32(bitcast<u32>(f32(bit)) >> 23u)-127;
            mask = mask & (mask-1u);
            var id: i32 = (groupId%24)*64+16*k+index;
            var strip: vec4f = textureLoad(planeTex,vec2i(id,groupId/24),0);
            if (abs(dot(center,strip.xy)+strip.z)<=strip.w) { keep = keep | bit; }
        }
        bits[k] = f32(keep);
    }
    return bits;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
