// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunlight: f32,
    clouds: f32,
    wind: f32,
    lichen: f32,
    haze: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var rootsTex: texture_2d<f32>;

// A row can intersect the pixel only between the lowest root
// and the highest plume in its footprint. Keep bounds in world units.
fn draw(pixel: vec2f) -> vec4f {
    var cell: i32 = i32(pixel.x);
    var row: i32 = i32(pixel.y);
    var bottom: f32 = 97.0;
    var top: f32 = -97.0;
    for (var k: i32 = -2; k<=1; k++) {
        var i: i32 = cell+k;
        if (i<0 || i>=64) { continue; }
        var root: vec2f = textureLoad(rootsTex,vec2i(i,row),0).xy;
        if (root.y<0.029) { continue; }
        bottom = min(bottom,root.x-0.0191);
        top = max(top,root.x+root.y+0.0191);
    }
    // The same along the slope, for a ray that crosses the rows.
    var low: f32 = 97.0;
    var high: f32 = -97.0;
    for (var k: i32 = -4; k<=4; k++) {
        var root: vec2f = textureLoad(rootsTex,vec2i(cell,(row+k+120)%120),0).xy;
        if (root.y<0.029) { continue; }
        low = min(low,root.x-0.0191);
        high = max(high,root.x+root.y+0.0191);
    }
    return vec4f(bottom,top,low,high);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
