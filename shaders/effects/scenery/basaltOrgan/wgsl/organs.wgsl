// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    swell: f32,
    sunlight: f32,
    mist: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 7.48245949;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn sq(x: f32) -> f32 { return x * x; }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x*71+4)*1597334677u) ^ (u32(p.y*83+3)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

const HEX: f32 = 0.72;
const ROW: f32 = 0.62353829;

fn glide() -> f32 { return fract(uniforms.time)*PERIOD_Z; }

// Store the end faces of the colonnade in a staggered axial lattice.
// Compress the shelves toward the entrance without sliding the mouth.
fn draw(pixel: vec2f) -> vec4f {
    var id: vec2f = floor(pixel)-vec2f(42.0,36.0);
    var key: vec2f = vec2f(id.x,wrapMod(id.y,12.0));
    var a: f32 = hash21(vec2i(key));
    var b: f32 = hash21(vec2i(key+vec2f(7.0,3.0)));
    var c: f32 = hash21(vec2i(key+vec2f(4.0,1.0)));
    var center: vec2f = id*vec2f(0.5*HEX,ROW)-vec2f(0.0,glide());
    var z: f32 = center.y;
    var x: f32 = abs(center.x-0.12*sin(key.y*TAU/12.0)+0.067);
    var reach: f32 = smoothstep(7.3,15.2,z);
    var throat: f32 = 2.68-0.73*reach+0.212*cos(key.y*TAU/6.0+0.96*center.x);
    // Far behind the shot the cave closes.
    var shut: f32 = 1.0-smoothstep(-10.7,-5.0,z);
    throat -= 3.1*shut;
    var terrace: f32 = x-throat+(a-0.5)*0.496;
    var low: f32 = -0.72+0.19*c;
    low += smoothstep(-0.64,0.31,terrace)*(0.58+0.57*a);
    low += smoothstep(-0.01,0.98,terrace)*(0.28+0.52*b);
    low += smoothstep(0.42,1.64,terrace)*(0.19+0.57*c);
    var span: f32 = 5.12-2.14*reach+0.24*cos(key.y*TAU/6.0);
    var vault: f32 = 5.19-0.88*reach+0.292*cos(key.y*TAU/4.0-0.61);
    span = max(0.05,span-5.3*shut);
    var rib: f32 = sq(sat(x/span));
    var high: f32 = 1.18+vault*sqrt(max(0.0,1.0-rib))-x*0.19;
    high -= 0.63*c+0.385*b-0.22;
    var wall: f32 = smoothstep(-0.21,0.17,x-(span-0.29+(b-0.5)*0.77));
    low = mix(low,max(low,high+0.17),wall);
    var surf: f32 = smoothstep(-0.77,-0.22,terrace);
    low = max(low,mix(-0.37,0.044+0.137*c,surf));
    return vec4f(low,high,a,b);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
