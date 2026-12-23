// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    gearTurn: f32,
    pendulum: f32,
    sunbeams: f32,
    dialGlow: f32,
    brass: f32,
    dust: f32,
    altitude: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

// The same train drives both side galleries. Store profile distances to
// the web, bearing and axle, with the cast relief in the last channel.
const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn gearCut(d: vec2f, rPitch: f32, teeth: f32, rot: f32) -> vec4f {
    var r: f32 = length(d);
    var rim: f32 = rPitch*0.817;
    var hub: f32 = rPitch*0.237;
    var axle: f32 = max(0.085,rPitch*0.102);
    var rimD: f32 = r-rPitch;
    if (rimD>0.19) { return vec4f(rimD-0.06,r-hub,r-axle,0.093); }
    var angle: f32 = atan2(d.y,d.x+0.000001)-rot;
    var addendum: f32 = clamp(cos(angle*teeth)*2.12,-1.0,1.0)*0.043-0.001;
    var gap: f32 = (r-hub)/(rim-hub);
    var span: f32 = clamp(gap,0.0,1.0);
    var spokeA: f32 = abs(wrapMod(angle+PI/6.0,TAU/6.0)-PI/6.0);
    var spoke: f32 = spokeA*r;
    var width: f32 = (0.070-0.037*span+0.030*pow(abs(2.0*span-1.0),4.0))*rPitch;
    var hole: f32 = max(max(hub-r,r-rim),width-spoke);
    var web: f32 = max((rimD-addendum)*0.60,-hole);
    var ring: f32 = 1.0-smoothstep(0.013,0.022,abs(r-rim-0.032));
    var lip: f32 = 1.0-smoothstep(0.009,0.022,abs(r-rPitch+0.088));
    var shell: f32 = (1.0-smoothstep(0.009,0.019,abs(spoke-width+0.013)))*smoothstep(0.0,0.08,gap)*(1.0-smoothstep(0.86,1.0,gap));
    var bolt: f32 = length(vec2f(abs(wrapMod(angle+PI/12.0,TAU/12.0)-PI/12.0)*r,r-rPitch*0.87));
    var cap: f32 = 1.0-smoothstep(0.015,0.033,bolt);
    var relief: f32 = 0.079+0.014*ring+0.009*lip+0.014*shell+0.026*cap;
    return vec4f(web,r-hub*0.86,r-axle,relief);
}

fn draw(pixel: vec2f) -> vec4f {
    var zy: vec2f = pixel/96.0-vec2f(3.0,0.50);
    var phase: f32 = fract(uniforms.gearTurn)*TAU;
    var a: vec4f = gearCut(zy-vec2f(-0.58,1.48),1.44,36.0,phase+0.15);
    var b: vec4f = gearCut(zy-vec2f(0.6588,3.2495),0.72,18.0,-2.0*phase+5.54706);
    var c: vec4f = gearCut(zy-vec2f(-0.1227,4.1601),0.48,12.0,3.0*phase+0.25920);
    var h: f32 = a.w;
    if (b.x<a.x) { h = b.w; }
    if (c.x<min(a.x,b.x)) { h = c.w; }
    return vec4f(min(a.xyz,min(b.xyz,c.xyz)),h);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
