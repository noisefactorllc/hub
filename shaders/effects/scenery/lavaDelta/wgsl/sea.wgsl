// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    surf: f32,
    sheen: f32,
    twilight: f32,
    incandescence: f32,
    steam: f32,
    ejecta: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }

fn tile(p: vec2f, count: vec2f) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-count*floor(l/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}
fn weather(p: vec2f, size: f32) -> f32 {
    var k: vec2f = vec2f(size);
    var u: vec2f = p*(size/24.0);
    return tile(u,k)*0.549+tile(u*2.0,k*2.0)*0.271+tile(u*4.0,k*4.0)*0.131+tile(u*8.0,k*8.0)*0.049;
}
fn coastline(z: f32) -> f32 {
    var a: f32 = cp(z);
    return 2.237+2.291*cos(2.0*a-4.189)+0.319*sin(7.0*a+1.73)+0.139*cos(a*19.0+0.71);
}

fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = pixel/26.6666667;
    var t: f32 = wave();
    var z: f32 = cp(p.y);
    var x: f32 = p.x*0.261799388;
    var edge: f32 = p.x-coastline(p.y);
    var r: f32 = weather(p+vec2f(0.571*cos(t),0.531*sin(t)),17.0);
    var a: f32 = 6.0*x+z+3.0*t+3.171*r+1.531*sin(z*3.0+2.0*t)+0.411*sin(x*5.0+z*13.0-t);
    var b: f32 = 11.0*x-z*4.0+t*4.0+0.47*cos(z*7.0+t*2.0);
    var c: f32 = 17.0*x+8.0*z+7.0*t;
    var swell: f32 = sq(0.5+0.5*sin(a))+0.43*sq(0.5+0.5*sin(b));
    var wake: f32 = (1.0-smoothstep(0.47,4.13,edge))*smoothstep(0.0,0.37,p.x)*(1.0-smoothstep(22.0,24.0,p.x));
    var chop: f32 = weather(p+vec2f(0.531*sin(t*2.0+z),0.71*cos(t)),103.0);
    var y: f32 = (swell-0.479+0.177*cos(c)+0.47*(r-0.53)+0.271*(chop-0.541))*(0.084+0.241*uniforms.surf+0.081*wake);
    var sharp: f32 = pow(sat(swell*0.831),3.0);
    y += (sharp-0.217)*(0.037+0.051*uniforms.surf)*(0.36+0.81*wake);
    var bubbles: f32 = smoothstep(0.839,1.277,swell+0.471*(chop-0.491)+0.241*wake);
    return vec4f(y,r,chop,bubbles);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
