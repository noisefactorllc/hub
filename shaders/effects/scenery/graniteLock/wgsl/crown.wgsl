// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    fill: f32,
    pressure: f32,
    lamps: f32,
    weather: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var binsTex: texture_2d<f32>;

// One tile word for the mooring and vegetation, one for the finer
// branches, and a separate word for the transparent splash droplets.
fn draw(pixel: vec2f) -> vec4f {
    var words: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i < 40; i++) {
        var rangeBits: vec4f = textureLoad(binsTex,vec2i(pixel)+vec2i(56*i,0),0);
        if (dot(rangeBits,vec4f(1.0)) < 0.5) { continue; }
        if (i < 18) { words.x += f32(1u<<u32(i)); }
        else if (i < 27) { words.z += f32(1u<<u32(i-18)); }
        else { words.y += f32(1u<<u32(i-27)); }
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
