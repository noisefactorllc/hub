// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    heat: f32,
    glaze: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var woodTex: texture_2d<f32>;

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
    var tree: i32 = i32(pixel.x)/56;
    var intervals: vec2f = vec2f(28.0,23.0);
    var tile: vec2f = floor(pixel)-vec2f(56.0*f32(tree),0.0);
    var rear: bool = false;
    if (rigChanged()) {
        intervals.x = 14.0;
        rear = tile.x>=28.0;
        if (rear) { tile.x -= 28.0; }
    } else if (tree>=12) {
        return vec4f(0.0);
    }
    var lo: vec2f = tile/intervals-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0)/intervals;
    var low: vec2f = vec2f(1.0)-abs(lo);
    var high: vec2f = vec2f(1.0)-abs(hi);
    var h: vec2f = sqrt(high*high+hi*hi);
    var l: vec2f = sqrt(low*low+lo*lo);
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane < 4; lane++) {
        var mask: u32 = 0u;
        for (var j: i32 = 0; j < 20; j++) {
            var k: i32 = 20*lane+j;
            var a: vec4f = textureLoad(woodTex,vec2i(k,2*tree),0);
            var b: vec4f = textureLoad(woodTex,vec2i(k,2*tree+1),0);
            // Test the tapered hull against each hemisphere independently.
            // A limb crossing the eye plane can occupy cells on both sides.
            if (rear) { a.z = -a.z; b.z = -b.z; }
            if (max(a.z+a.w,b.z+b.w)<0.0 || min(a.z-a.w,b.z-b.w)>58.0) { continue; }
            var nearL: vec2f = max(a.xy*low-a.z*lo+l*a.w,b.xy*low-b.z*lo+l*b.w);
            var nearR: vec2f = max(a.z*hi-a.xy*high+h*a.w,b.z*hi-b.xy*high+h*b.w);
            if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))> -0.021) {
                mask = mask | (1u<<u32(j));
            }
        }
        words[lane] = f32(mask);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
