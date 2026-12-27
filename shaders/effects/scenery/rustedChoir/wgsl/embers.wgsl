// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    corrosion: f32,
    mistDepth: f32,
    wetness: f32,
    cutting: f32,
    sprayMist: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn arcY(t: f32) -> f32 { return 5.617+0.717*cos(2.0*t)+0.147*sin(6.0*t); }

fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.x);
    var t: f32 = clockPhase();
    var src: vec3f = vec3f(0.0);
    var f: f32 = f32(i);
    var h: f32 = hashCell(vec2i(vec2f(f,11.0)));
    var turnOff: f32 = hashCell(vec2i(vec2f(f,77.0)));
    var r: f32 = hashCell(vec2i(vec2f(f,21.0)));
    var phase: f32 = fract(uniforms.time);
    var age: f32 = fract(phase*(8.0+floor(4.0*r))+h);
    var u: f32 = min(1.0,1.29*age);
    var fall: f32 = arcY(t)-0.117;
    var vel: vec3f = vec3f(-1.51-1.76*r+0.291*cos(f*3.3),-0.171-2.171*h,(turnOff-0.51)*3.61);
    var grav: f32 = fall+vel.y;
    var pos: vec3f = src+vel*u-vec3f(0.0,grav*u*u,0.0);
    var v: vec3f = vel-vec3f(0.0,2.0*grav*u,0.0);
    if (age > 1.0/1.29) {
        var a: f32 = (age-1.0/1.29)*4.448;
        var jump: f32 = 0.41+2.31*h;
        pos += vec3f(-1.71*r*a,jump*a*(1.0-a),a*(turnOff-0.5)*1.937);
        v = vec3f(-1.71*r,jump*(1.0-2.0*a),(turnOff-0.5)*1.937)*3.0;
    }
    if (pixel.y < 1.0) { return vec4f(pos,age); }
    return vec4f(v,0.009+0.018*h);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
