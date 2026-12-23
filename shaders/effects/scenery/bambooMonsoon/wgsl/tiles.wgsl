// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    rain: f32,
    lanterns: f32,
    mist: f32,
    wind: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var spanTex: texture_2d<f32>;
@group(0) @binding(2) var planeTex: texture_2d<f32>;

// Match the group ordering in the ray walk. Each lane stores a
// lossless set of candidate branches in the shared tile surface.
fn draw(pixel: vec2f) -> vec4f {
    var x: i32 = i32(pixel.x)+1152*((i32(pixel.y)/48)%2);
    var y: i32 = i32(pixel.y)%48+48*(i32(pixel.y)/96);
    var groupRow: i32 = x/72+32*(y/48);
    var column: vec4f = textureLoad(spanTex,vec2i(x%72,groupRow),0);
    var row: vec4f = textureLoad(spanTex,vec2i(72+y%48,groupRow),0);
    var bits: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i<4; i++) {
        bits[i] = f32(u32(column[i]) & u32(row[i]));
    }
    if (y>=96) { return bits; }
    // Outer bins also collect rays beyond the nominal film on very
    // wide or tall canvases. Their rectangular bounds are sufficient.
    var tx: i32 = x%72;
    var ty: i32 = y%48;
    if (tx==0 || tx==71 || ty==0 || ty==47) { return bits; }
    var center: vec2f = vec2f(f32(tx)-35.5,f32(ty)-23.5);
    for (var k: i32 = 0; k<4; k++) {
        var mask: u32 = u32(bits[k]);
        var keep: u32 = 0u;
        for (var j: i32 = 0; j<16; j++) {
            if (mask==0u) { break; }
            var bit: u32 = mask & (~mask+1u);
            var index: i32 = i32(bitcast<u32>(f32(bit)) >> 23u)-127;
            mask = mask & (mask-1u);
            var id: i32 = (x/72)*64+16*k+index;
            var strip: vec4f = textureLoad(planeTex,vec2i(id,y/48),0);
            if (abs(dot(center,strip.xy)+strip.z)<=strip.w) { keep = keep | bit; }
        }
        bits[k] = f32(keep);
    }
    return bits;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
