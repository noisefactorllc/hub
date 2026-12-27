// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    filaments: f32,
    fluting: f32,
    spread: f32,
    undulation: f32,
    transmission: f32,
    dew: f32,
    veil: f32,
    focus: f32,
    aperture: f32,
    drift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var beadsTex: texture_2d<f32>;

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }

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

fn sporeView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = phase();
    var z: f32 = (uniforms.approach-0.5)*1.131;
    return vec3f(-0.133+0.761*(uniforms.travel-0.5)+0.117*sin(2.0*t),0.611+0.381*uniforms.altitude-0.091*cos(t),z);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5);
    eye = clamp(eye,vec3f(-4.0,0.3,-9.0),vec3f(4.0,9.0,9.0));
    // Follow the stream banks and the moss cushion around the main stalk.
    var z: f32 = eye.z;
    var channel: f32 = -0.67+0.331*sin(z*1.471-2.311)+0.159*cos(z*3.319+0.197)+0.151*sin(z*0.473);
    var bank: f32 = abs(eye.x-channel)-0.093-0.077*sin(3.137*z)-0.091*cos(1.731*z);
    var mound: vec2f = (eye.xz-vec2f(1.61,4.43))*vec2f(1.091,1.37);
    var floorY: f32 = 0.66+0.481*smoothstep(-0.26,1.211,bank)
        +0.147*sin(1.317*z)*smoothstep(-0.131,1.711,bank)
        +0.19*exp(-dot(mound,mound))
        -0.471*(1.0-smoothstep(0.93,2.47,z)-smoothstep(1.071,2.84,-z));
    eye.y = mix(eye.y,max(eye.y,floorY),sporeView());
    return eye;
}

// A signed cube chart bounds each projected sphere against the tiles
// on every face it touches. Each word retains the original bead order.
fn draw(pixel: vec2f) -> vec4f {
    var group: i32 = i32(pixel.x)/72;
    if (group>=3 && sporeView()<=0.0) { return vec4f(0.0); }
    var face: i32 = (i32(pixel.x)/24)%3;
    var tile: vec2f = (pixel-vec2f(24.0*floor(pixel.x/24.0),24.0*floor(pixel.y/24.0)))/12.0-vec2f(1.0);
    var eye: vec3f = camera();
    var packedWords: vec4f = vec4f(0.0);
    for (var c: i32 = 0; c < 4; c++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j < 14; j++) {
            var i: i32 = 56*group+14*c+j;
            var bead: vec4f = textureLoad(beadsTex,vec2i(i,0),0);
            var v: vec3f = bead.xyz-eye;
            if (face==1) { v=v.yzx; }
            if (face==2) { v=v.zxy; }
            if (pixel.y>=24.0) { v.z=-v.z; }
            if (v.z+bead.w<=0.0) { continue; }
            var delta: vec2f = abs(v.xy-v.z*tile);
            if (max(delta.x,delta.y)<=abs(v.z)/24.0+2.001*bead.w+0.00001) {
                bits = bits | (1u<<u32(j));
            }
        }
        packedWords[c] = f32(bits);
    }
    return packedWords;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
