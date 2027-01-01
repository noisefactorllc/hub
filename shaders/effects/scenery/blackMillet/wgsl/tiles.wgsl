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
@group(0) @binding(1) var clumpTex: texture_2d<f32>;

// The page list changes per tile, not per ray. Split it between channels
// so every occupancy bit survives the float texture round trip.
fn draw(pixel: vec2f) -> vec4f {
    let tile = vec2i(pixel);
    var pages = vec2u(0u);
    for (var g: i32 = 0; g<40; g++) {
        let x = vec4u(textureLoad(clumpTex,vec2i(tile.x,140+g),0));
        let y = vec4u(textureLoad(clumpTex,vec2i(96+tile.y,140+g),0));
        if (any((x & y)!=vec4u(0u))) {
            pages[g/20] |= 1u<<u32(g%20);
        }
    }
    return vec4f(f32(pages.x),f32(pages.y),0.0,0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
