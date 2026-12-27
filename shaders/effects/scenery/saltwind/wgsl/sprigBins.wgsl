// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunlight: f32,
    flowers: f32,
    wind: f32,
    clouds: f32,
    chop: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var sprigsTex: texture_2d<f32>;

fn sunshine() -> vec3f { return normalize(vec3f(-0.871,0.713,-0.239)); }

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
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

fn aegeanView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = wave();
    return vec3f(0.791*(uniforms.travel-0.5)+0.121*sin(2.0*t),1.761+0.41*(uniforms.altitude-0.5)-0.17*(uniforms.approach-0.5),1.57*(uniforms.approach-0.5)-0.621);
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),2.5);
    // Follow the staircase below roof height. Above the ridge the
    // view can move freely out over the harbour and across the roofs.
    var highView: f32 = smoothstep(9.41,13.37,eye.y);
    var run: f32 = max(0.0,abs(eye.z)-1.41);
    var lengthLimit: f32 = mix(9.59,5.69,step(0.0,eye.z))+12.31*highView;
    eye.z = sign(eye.z)*(min(1.41,abs(eye.z))+run/(1.0+run/lengthLimit));
    var sideRun: f32 = max(0.0,abs(eye.x)-0.52);
    var halfLane: f32 = mix(0.16,0.18,step(0.0,eye.x))+15.32*highView;
    eye.x = sign(eye.x)*(min(0.52,abs(eye.x))+sideRun/(1.0+sideRun/halfLane));
    var rise: f32 = 0.146*max(0.0,-2.38-eye.z);
    eye.y = max(1.06+rise,eye.y);
    return eye;
}

fn draw(pixel: vec2f) -> vec4f {
    var groupId: i32 = i32(pixel.x)/64;
    var q: vec2f = floor(pixel)-vec2f(64.0*f32(groupId),0.0);
    var lo: vec2f = q/vec2f(32.0,24.0)-vec2f(1.0);
    var hi: vec2f = lo+vec2f(1.0)/vec2f(32.0,24.0);
    var l: vec2f = vec2f(1.0)-abs(lo);
    var h: vec2f = vec2f(1.0)-abs(hi);
    var sunward: bool = pixel.y>=48.0;
    if (groupId>=33 && (sunward || aegeanView()<=0.0)) { return vec4f(0.0); }
    var pencil: vec2f = sunshine().yz/sunshine().x;
    var center: vec2f = (q+vec2f(0.5,-47.5))*vec2f(0.1,0.4)-vec2f(0.5,1.0);
    var words: vec4f = vec4f(0.0);
    for (var i: i32 = 0; i<4; i++) {
        var bits: u32 = 0u;
        for (var j: i32 = 0; j<20; j++) {
            var k: i32 = 80*groupId+20*i+j;
            var p: vec3f = textureLoad(sprigsTex,vec2i(k,0),0).xyz;
            var e: vec3f = textureLoad(sprigsTex,vec2i(k,1),0).xyz;
            if (sunward) {
                var point: vec3f = p+camera();
                var gap: vec2f = abs(point.yz-point.x*pencil-center);
                var radius: vec2f = e.yz+e.x*abs(pencil)+vec2f(0.051,0.201);
                if (gap.x<radius.x && gap.y<radius.y) { bits |= 1u<<u32(j); }
                continue;
            }
            // Opposite half-rays share a tile. The intersection still uses signed depth.
            p.z = abs(p.z);
            var nearL: vec2f = (p.xy+e.xy)*l-p.z*lo+abs(lo)*e.z;
            var nearR: vec2f = p.z*hi-(p.xy-e.xy)*h+abs(hi)*e.z;
            if (min(min(nearL.x,nearL.y),min(nearR.x,nearR.y))>=-0.0003*(1.0+uniforms.altitude)) { bits = bits | (1u<<u32(j)); }
        }
        words[i] = f32(bits);
    }
    return words;
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
