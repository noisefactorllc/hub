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
@group(0) @binding(1) var beamTex: texture_2d<f32>;

// Each source pencil can touch several receiver tiles. Bound its
// projected ellipse against the entire tile before the pixel gather.
fn draw(pixel: vec2f) -> vec4f {
    var groupIndex: i32 = i32(pixel.y)/72;
    var start: i32 = max(0,groupIndex-1)*84;
    var width: i32 = 9;
    var level: i32 = 0;
    if (groupIndex>0) { width = 15; level = 72; }
    var cell: vec2i = vec2i(i32(pixel.x)+48,i32(pixel.y)%72+72);
    var masks: vec4f = vec4f(0.0);
    for (var k: i32 = 0; k<4; k++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<21; j++) {
            var index: i32 = start+21*k+j;
            if (index>=width*width) { break; }
            var delta: vec2i = vec2i(index%width,index/width)-vec2i(width/2);
            var ij: vec2i = vec2i((cell.x+delta.x)%48,(cell.y+delta.y)%72+level);
            var focusRay: vec4f = textureLoad(beamTex,ij,0);
            var gap: vec2f = max(vec2f(0.0),abs(vec2f(delta)+focusRay.xy)-vec2f(0.5001));
            if (dot(gap,gap)>14.44 || focusRay.z<=0.0) { continue; }
            var m: vec3f = textureLoad(beamTex,ij+vec2i(48,0),0).xyz;
            // Maximize the Gaussian over the unconstrained axis. The
            // larger of the two resulting distances is a lower bound.
            var det: f32 = max(0.0,m.x*m.z-0.25*m.y*m.y);
            var tail: vec2f = gap*gap*det/max(vec2f(0.000001),-m.zx);
            if (max(tail.x,tail.y)>18.1) { continue; }
            bits = bits | (1u<<u32(j));
        }
        masks[k] = f32(bits);
    }
    return masks;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
