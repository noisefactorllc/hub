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
    heave: f32,
    wash: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var arcTex: texture_2d<f32>;

fn phaseAngle() -> f32 { return fract(uniforms.time)*6.28318530718; }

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

fn almanacView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn shotOrigin() -> vec3f {
    var t: f32 = phaseAngle();
    return vec3f(1.61*(uniforms.travel-0.05)+0.107*sin(t),2.271+0.681*(uniforms.altitude-0.37)+0.051*sin(3.0*t),2.371*(uniforms.approach-0.5));
}

fn camera() -> vec3f {
    var eye: vec3f = shotOrigin();
    if (!rigChanged()) { return eye; }
    eye = rigOrigin(eye,vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.0);
    // Limit the dolly to the mapped inlet, easing out toward its margins.
    var xRun: f32 = max(0.0,abs(eye.x)-1.71);
    var zRun: f32 = max(0.0,abs(eye.z)-1.37);
    var xLimit: f32 = mix(9.29,10.29,step(0.0,eye.x));
    var zLimit: f32 = mix(14.63,11.63,step(0.0,eye.z));
    eye.x = sign(eye.x)*(min(1.71,abs(eye.x))+xRun/(1.0+xRun/xLimit));
    eye.z = sign(eye.z)*(min(1.37,abs(eye.z))+zRun/(1.0+zRun/zLimit));
    var lift: f32 = max(0.0,eye.y-4.1);
    var tide: f32 = 1.61+0.85*smoothstep(2.0,4.0,abs(eye.z));
    var inland: f32 = max(0.0,-eye.x-0.36);
    var shelf: f32 = 1.71+0.61*inland+2.43*smoothstep(0.21,3.31,inland)+min(2.93,0.59*max(0.0,inland-1.4));
    var reef: f32 = 4.7*smoothstep(3.71,6.13,eye.x)*smoothstep(5.3,8.7,-eye.z);
    var ridge: f32 = max(shelf,reef);
    ridge = max(ridge,14.0*smoothstep(7.31,9.0,-eye.x)*smoothstep(9.31,11.5,eye.z));
    eye.y = max(max(tide,ridge),min(eye.y,4.1)+lift/(1.0+lift/27.9));
    return eye;
}


// Group the signed directions into cube faces. A bead touching a face
// boundary contributes to both bounds, including its defocused halo.
fn draw(pixel: vec2f) -> vec4f {
    var j: i32 = i32(pixel.x);
    var face: i32 = i32(pixel.y);
    var eye: vec3f = camera();
    var lo: vec2f = vec2f(3.0);
    var hi: vec2f = vec2f(-3.0);
    var pixelSize: f32 = 0.691/min(uniforms.resolution.y,uniforms.resolution.x*1.19);
    var focal: f32 = 7.0*uniforms.focus+1.811;
    for (var i: i32 = 0; i<32; i++) {
        var drop: vec4f = textureLoad(arcTex,vec2i(i,j),0);
        if (drop.w<=0.00001) { continue; }
        var rel: vec3f = drop.xyz-eye;
        var reach: f32 = length(rel);
        var blur: f32 = 0.0021*max(focal,abs(reach-focal));
        var pad: f32 = drop.w+blur+pixelSize*reach+0.00001;
        var p: vec3f = rel;
        if (face%3==1) { p=rel.yzx; }
        if (face%3==2) { p=rel.zxy; }
        if (face>=3) { p.z=-p.z; }
        if (p.z+pad<=0.0 || max(abs(p.x),abs(p.y))>p.z+2.0*pad) { continue; }
        if (p.z<=pad) { return vec4f(-1.0,-1.0,1.0,1.0); }
        var centre: vec2f = p.xy/p.z;
        var size: vec2f = (vec2f(1.0)+abs(centre))*pad/(p.z-pad)+vec2f(0.0001);
        lo = min(lo,max(vec2f(-1.0),centre-size));
        hi = max(hi,min(vec2f(1.0),centre+size));
    }
    return vec4f(lo,hi);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
