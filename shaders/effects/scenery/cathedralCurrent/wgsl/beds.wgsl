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
@group(0) @binding(1) var binTex: texture_2d<f32>;

// Project the live branch bounds into a screen grid. Pack the banks in
// separate channels, preserving all overlaps even between distant roots.
@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn draw(pixel: vec2f) -> vec4f {
    var band: i32 = i32(pixel.y);
    var x: f32 = (pixel.x-192.0)/55.5;
    var field: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i<2; i++) {
        var rows: u32 = 0u;
        var z: f32 = 3.417-1.211*f32(i);
        var base: i32 = i32(floor((x+1.65*(uniforms.travel-0.5)/z)/0.231))+10;
        var first: i32 = max(0,base-3);
        var stop: i32 = min(20,base+4);
        if (rigChanged()) {
            first = 0;
            stop = 20;
        }
        for (var cell: i32 = first; cell<stop; cell++) {
            var row: i32 = i*20+cell;
            var masks: vec4f = textureLoad(binTex,vec2i(row,band),0);
            var cols: vec4f = textureLoad(binTex,vec2i(row,i32(pixel.x)+128),0);
            var overlap: u32 = (u32(masks.x)&u32(cols.x)) | (u32(masks.y)&u32(cols.y)) | (u32(masks.z)&u32(cols.z));
            if (overlap!=0u) { rows = rows | (1u<<u32(cell)); }
        }
        field[i] = f32(rows);
    }
    return field;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
