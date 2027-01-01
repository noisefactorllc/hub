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
@group(0) @binding(2) var bristleTex: texture_2d<f32>;

// Store horizontal and vertical spans separately. Intersecting the two
// bit sets gives the rectangle test for a tile. Kernel heads occupy the
// first rows, followed by pages of stalks.
fn draw(pixel: vec2f) -> vec4f {
    let x = i32(pixel.x);
    let row = i32(pixel.y);
    let axis = select(1,0,x<96);
    let cell = x-96*axis;
    let extent = select(80,96,axis==0);
    var a = f32(cell-extent/2)/32.0;
    var b = a+0.03125;
    if (cell==0) { a = -100.0; }
    if (cell==extent-1) { b = 100.0; }
    let kernels = row<140;
    if (kernels) {
        let stem = select(row+172,row,row<68);
        let hull = textureLoad(boundsTex,vec2i(0,stem*4+1),0);
        if (a>=hull[axis+2] || b<=hull[axis]) { return vec4f(0.0); }
    }
    var masks = vec4f(0.0);
    for (var k: i32 = 0; k<4; k++) {
        if (kernels && k==3) { break; }
        var bits = 0u;
        for (var j: i32 = 0; j<24; j++) {
            let id = k*24+j;
            var rect: vec4f;
            if (kernels) { rect = textureLoad(bristleTex,vec2i(id,row),0); }
            else { rect = textureLoad(boundsTex,vec2i(0,(row-140)*96+id),0); }
            if (a<rect[axis+2] && b>rect[axis]) {
                bits = bits | (1u<<u32(j));
            }
        }
        masks[k] = f32(bits);
    }
    return masks;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
