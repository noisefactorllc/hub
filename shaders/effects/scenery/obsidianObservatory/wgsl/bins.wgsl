// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    orbit: f32,
    track: f32,
    altitude: f32,
    starlight: f32,
    lamps: f32,
    brass: f32,
    polish: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var boundsTex: texture_2d<f32>;

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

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

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn meridian() -> f32 { return 1.023-0.493*(uniforms.track-0.5); }
fn radial(az: f32) -> vec3f { return vec3f(sin(az),0.0,cos(az)); }

fn moonAxis() -> vec3f { return normalize(0.95*radial(meridian())+vec3f(0.0,1.0,0.0)); }
fn footprintAt(p: vec3f) -> vec2f {
    var a: vec3f = moonAxis();
    return p.xz-p.y*a.xz/a.y;
}

// Both the wall lining and the furniture use the same wrapped bay index.

fn focalLength() -> f32 {
    return 0.61+0.077*smoothstep(0.62,1.46,uniforms.resolution.x/uniforms.resolution.y);
}

// Each tile rejects solids wholly outside any of its frustum planes.
fn draw(pixel: vec2f) -> vec4f {
    var groupId: i32 = i32(pixel.x)/80;
    var column: i32 = 2+i32(pixel.y)/48;
    var stride: vec2f = vec2f(80.0,48.0);
    var tile: vec2f = floor(pixel)-vec2f(f32(groupId),f32(column-2))*stride;
    var extent: vec2f = uniforms.resolution/(min(uniforms.resolution.y,uniforms.resolution.x*1.17)*focalLength());
    if (rigChanged()) { extent *= rigFov(); }
    var lo: vec2f = (tile/stride-vec2f(0.5))*extent;
    var hi: vec2f = lo+extent/stride;
    var words: vec4f = vec4f(0.0);
    for (var lane: i32 = 0; lane<4; lane++) {
        var mask: u32 = 0u;
        for (var k: i32 = 0; k<24; k++) {
            var i: i32 = groupId*96+lane*24+k;
            if (column==4) {
                var p: vec3f = textureLoad(boundsTex,vec2i(0,i),0).xyz;
                var ext: vec3f = textureLoad(boundsTex,vec2i(1,i),0).xyz;
                var axis: vec3f = moonAxis();
                var reach: vec2f = ext.xz+abs(axis.xz)*ext.y/axis.y;
                var offset: vec2f = (tile+vec2f(0.5)-0.5*stride)*vec2f(0.25,0.41666667);
                var left: vec2f = abs(footprintAt(p)-offset)-reach-vec2f(0.126,0.209);
                if (max(left.x,left.y)<0.0) { mask = mask | (1u<<u32(k)); }
                continue;
            }
            var c: vec3f = textureLoad(boundsTex,vec2i(column,i),0).xyz;
            var r: vec3f = textureLoad(boundsTex,vec2i(4,i),0).xyz;
            if (c.z+r.z<0.0) { continue; }
            var dist: vec2f = max(lo*c.z-c.xy-abs(lo)*r.z,c.xy-hi*c.z-abs(hi)*r.z)-r.xy;
            if (max(dist.x,dist.y)<0.0001) { mask = mask | (1u<<u32(k)); }
        }
        words[lane] = f32(mask);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
