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
    wind: f32,
    ember: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var densityTex: texture_2d<f32>;

// Offset the shadow probes in the same sheared coordinates as the eye.
// A short directional path and a wider sky path model direct and diffuse
// transmission without rerunning the turbulence for every shadow ray.
fn slot(z: i32) -> vec2i {
    return vec2i(z%8,z/8)*128;
}
fn extinction(p: vec3f) -> f32 {
    if (min(p.x,min(p.y,p.z))<0.0 || p.x>=128.0 || p.y>=128.0 || p.z>=64.0) { return 0.0; }
    return textureLoad(densityTex,slot(i32(p.z))+vec2i(p.xy),0).x;
}
fn draw(pixel: vec2f) -> vec4f {
    var core: vec4f = textureLoad(densityTex,vec2i(pixel),0);
    if (core.x<0.002) { return vec4f(0.0); }
    var id: vec2i = vec2i(pixel)/128;
    var p: vec3f = vec3f(pixel-128.0*vec2f(id),f32(id.x+8*id.y)+0.5);
    var light: vec3f = vec3f(-1.63,1.33,-0.478);
    var nearD: f32 = extinction(p+light);
    var mid: f32 = extinction(p+light*2.3)+1.33*extinction(p+light*4.73);
    var farD: f32 = extinction(p+light*8.1)+1.71*extinction(p+light*13.3)+2.29*extinction(p+light*21.1);
    var optical: f32 = 0.541*nearD+0.687*mid+0.632*farD;
    var dome: f32 = extinction(p+vec3f(-1.23,2.89,-0.73))+extinction(p+vec3f(1.61,7.93,0.79));
    dome += extinction(p+vec3f(-7.0,14.49,-0.09));
    var rim: f32 = exp(-0.914*optical)*(1.0-0.476*core.x);
    var bounce: f32 = 0.141*exp(-0.34*optical)+0.211*exp(-1.02*dome);
    var tilt: f32 = clamp(0.495+(extinction(p-light*1.16)-nearD)*0.58,0.0,1.0);
    var scatter: f32 = (0.013+rim*(0.108+0.301*tilt)+bounce*(0.168+0.342*tilt))*(0.56+0.571*core.y+0.62*core.z);
    var smoke: vec3f = vec3f(0.054,0.059,0.074)*(0.61+core.y*0.62)+vec3f(0.763,0.72,0.701)*scatter;
    smoke += vec3f(0.226,0.042,0.011)*uniforms.ember*exp(-p.y*0.149)*(0.94-0.56*core.x);
    var tau: f32 = 1.0-exp(-1.166*core.x);
    return vec4f(tau*smoke,tau);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
