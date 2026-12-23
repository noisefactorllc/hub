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
    curl: f32,
    pulse: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var boundsTex: texture_2d<f32>;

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

fn slopeOf(row: f32) -> f32 {
    if (!rigChanged()) { return row/128.0-0.5; }
    var s = row/128.0-1.0;
    return s/(1.0-abs(s));
}

fn draw(pixel: vec2f) -> vec4f {
    var page: i32 = i32(pixel.x)/40;
    var lift = 0.0054;
    var line = pixel.y-256.0*floor(pixel.y/256.0);
    if (rigChanged()) { lift *= pow(1.0+abs(slopeOf(line)),2.0); }
    var x: f32 = (pixel.x-f32(page)*40.0-20.0)/14.0;
    var masks: vec4f = vec4f(0.0);
    for (var k: i32 = 0; k<4; k++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<24; j++) {
            var p: vec4f = textureLoad(boundsTex,vec2i(96*page+24*k+j,i32(pixel.y)),0);
            var radius = 0.041+abs(p.y)*lift;
            var glow = 0.061;
            if (rigChanged() && p.z>0.00001) { glow *= max(1.0,3.5/p.z); }
            if (p.w<glow) { radius += glow; }
            // The end columns also carry the outermost fibers, so
            // their lights survive when the camera enters the cave.
            if (p.z>0.0 && abs(clamp(p.x,-1.39285714,1.39285714)-x)<radius) { bits = bits | (1u << u32(j)); }
        }
        masks[k] = f32(bits);
    }
    return masks;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
