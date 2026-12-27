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
    aperture: f32,
    sway: f32,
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

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn orchidView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotEye() -> vec3f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    return vec3f(0.481*(uniforms.travel-0.5)-0.067,0.496+0.311*(uniforms.altitude-0.5)+0.041*cos(t),0.691*(uniforms.approach-0.5)-0.231);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return shotEye(); }
    var eye: vec3f = rigOrigin(shotEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    if (eye.y<0.271) { eye.y = 0.18+0.008281/(0.362-eye.y); }
    return eye;
}

fn sun() -> vec3f { return normalize(vec3f(0.611,0.231,1.0)); }
// Tile the direct view, its reflection and the parallel shadow projection.
// Reject an AABB only if it lies wholly beyond a separating plane.
fn draw(pixel: vec2f) -> vec4f {
    var solar: bool = pixel.y>=128.0;
    var groupId: i32 = i32(pixel.x)/96;
    if (groupId>=8 && (solar || !rigChanged())) { return vec4f(0.0); }
    var eye: vec3f = camera();
    if (pixel.y>=64.0) { eye.y = 0.062-eye.y; }
    if (solar) { eye = vec3f(0.0); }
    var grid: vec2f = vec2f(48.0,32.0);
    var tile: vec2f = floor(pixel)-vec2f(f32(groupId)*96.0,64.0*floor(pixel.y/64.0));
    var lo: vec2f = tile/grid-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0)/grid;
    var low: vec2f = vec2f(1.0)-abs(lo);
    var high: vec2f = vec2f(1.0)-abs(hi);
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane<4; lane++) {
        var mask: u32 = 0u;
        for (var k: i32 = 0; k<24; k++) {
            var j: i32 = 96*groupId+lane*24+k;
            var center: vec3f = textureLoad(boundsTex,vec2i(0,j),0).xyz-eye;
            var ext: vec3f = textureLoad(boundsTex,vec2i(1,j),0).xyz;
            if (solar) {
                var tilt: vec2f = sun().xy/sun().z;
                var pos: vec2f = center.xy-tilt*center.z;
                var reach: vec2f = ext.xy+abs(tilt)*ext.z;
                var diff: vec2f = abs(pos-(tile+vec2f(0.5)-vec2f(32.0,16.0))*0.616)-reach;
                if (max(diff.x,diff.y)<0.313) { mask = mask | (1u<<u32(k)); }
                continue;
            }
            // Fold both hemispheres into the same conservative angular cell.
            center.z = abs(center.z);
            var left: vec2f = (center.xy+ext.xy)*low-center.z*lo+abs(lo)*ext.z;
            var right: vec2f = center.z*hi+abs(hi)*ext.z-(center.xy-ext.xy)*high;
            if (min(min(left.x,left.y),min(right.x,right.y))> -0.001) {
                mask = mask | (1u<<u32(k));
            }
        }
        words[lane] = f32(mask);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
