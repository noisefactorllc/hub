// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    canopy: f32,
    ripples: f32,
    mist: f32,
    tannin: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var boundsTex: texture_2d<f32>;

// Horizontal and vertical coverage are separable. Test each limb
// once per column and once per row, then intersect the packed masks.
fn draw(pixel: vec2f) -> vec4f {
    var groupId: i32 = i32(pixel.y)%54;
    var eye: i32 = i32(pixel.y)/54;
    var axis: i32 = 0;
    if (pixel.x>=72.0) { axis = 1; }
    var value: f32 = floor(pixel.x)-72.0*f32(axis);
    var first: vec2i = vec2i((groupId%27)*64,(groupId/27)*2+eye);
    var groups: vec4f = vec4f(0.0);
    for (var k: i32 = 0; k<4; k++) {
        var bits: f32 = 0.0;
        for (var j: i32 = 15; j>=0; j--) {
            var box: vec4f = textureLoad(boundsTex,first+vec2i(16*k+j,0),0);
            var gap: f32 = min(value-box[axis],box[axis+2]-value);
            bits = bits*2.0+step(0.0,gap);
        }
        groups[k] = bits;
    }
    return groups;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
