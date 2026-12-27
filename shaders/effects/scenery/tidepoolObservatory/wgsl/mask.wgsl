// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    revolve: f32,
    tide: f32,
    basalt: f32,
    rain: f32,
    patina: f32,
    ember: f32,
    storm: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var reefTex: texture_2d<f32>;

fn tauTime() -> f32 { return 6.28318530718*fract(uniforms.time); }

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

fn brassView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = tauTime();
    return vec3f(1.671*(uniforms.travel-0.5)+0.091*cos(2.0*t),0.641+0.417*uniforms.altitude+0.037*sin(2.0*t),1.191*(uniforms.approach-0.5));
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.85);
    // Pass to the seaward side of the instrument at low uniforms.altitude.
    // Allow the lens to cross the rings only once it clears the finial.
    var rise: f32 = max(0.0,eye.y-3.71);
    eye.y = max(0.51,min(3.71,eye.y)+rise/(1.0+rise/15.0));
    var above: f32 = smoothstep(4.79,6.71,eye.y);
    var xRun: f32 = max(0.0,abs(eye.x)-0.99);
    var reach: f32 = mix(4.01,1.31+6.0*above,step(0.0,eye.x));
    eye.x = sign(eye.x)*(min(abs(eye.x),0.99)+xRun/(1.0+xRun/reach));
    var freeLane: f32 = max(above,1.0-smoothstep(-1.93,-0.73,eye.x));
    var zRun: f32 = max(0.0,abs(eye.z)-0.91);
    var channel: f32 = mix(7.09,4.09+7.0*freeLane,step(0.0,eye.z));
    eye.z = sign(eye.z)*(min(abs(eye.z),0.91)+zRun/(1.0+zRun/channel));
    return eye;
}

fn draw(pixel: vec2f) -> vec4f {
    var groupId: i32 = i32(pixel.x)/52;
    if (groupId>=14 && brassView()<=0.0) { return vec4f(0.0); }
    var q: vec2f = floor(pixel)-vec2f(52.0*f32(groupId),0.0);
    var lo: vec2f = q/vec2f(26.0,21.0)-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0)/vec2f(26.0,21.0);
    var l: vec2f = vec2f(1.0)-abs(lo);
    var h: vec2f = vec2f(1.0)-abs(hi);
    var eye: vec3f = camera();
    var words: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i<4; i++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<20; j++) {
            var k: i32 = 80*groupId+20*i+j;
            var p: vec3f = textureLoad(reefTex,vec2i(k,0),0).xyz-eye;
            var e: vec3f = textureLoad(reefTex,vec2i(k,2),0).xyz;
            // Fold only the bound. The exact signed interval is tested
            // against the scene before solving a shell or blade intersection.
            p.z = abs(p.z);
            var nearL: vec2f = (p.xy+e.xy)*l-p.z*lo+abs(lo)*e.z;
            var nearR: vec2f = p.z*hi-(p.xy-e.xy)*h+abs(hi)*e.z;
            if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))>=-0.001) { bits=bits|(1u<<u32(j)); }
        }
        words[i]=f32(bits);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
