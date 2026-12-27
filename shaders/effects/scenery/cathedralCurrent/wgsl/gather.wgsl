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
@group(0) @binding(1) var foldTex: texture_2d<f32>;

fn square(a: f32) -> f32 { return a*a; }
// One bit per neighboring lobe. Include the tile half-size, plus
// antialiasing at the most distant supported view of the primary bell.
fn draw(pixel: vec2f) -> vec4f {
    var row: i32 = i32(pixel.y);
    var arm: i32 = i32(pixel.x)/64;
    var x: f32 = (pixel.x-64.0*f32(arm)-32.0)*0.03125;
    var y: f32 = f32(row-3)*0.054;
    var mask: u32 = 0u;
    for (var k: i32 = 0; k<21; k++) {
        var j: i32 = row+k/3-3;
        if (j<0 || j>=52) { continue; }
        var center: vec4f = textureLoad(foldTex,vec2i(arm*3+k%3,j),0);
        if (center.w<0.0001) { continue; }
        var gap: vec2f = max(abs(center.xy-vec2f(x,y))-vec2f(0.0157,0.0271),vec2f(0.0));
        if (dot(gap,gap)<square(center.w+0.0221)) { mask = mask | (1u<<u32(k)); }
    }
    return vec4f(f32(mask),0.0,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
