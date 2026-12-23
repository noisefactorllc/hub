// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    sway: f32,
    altitude: f32,
    sunbeam: f32,
    bounce: f32,
    strata: f32,
    dust: f32,
    shadows: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2Z(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    return mix(mix(hashCell(vec2i(vec2f(i.x,y0))),hashCell(vec2i(vec2f(i.x+1.0,y0))),u.x),
               mix(hashCell(vec2i(vec2f(i.x,y1))),hashCell(vec2i(vec2f(i.x+1.0,y1))),u.x),u.y);
}


fn fbm3Z(p: vec2f, repY: f32) -> f32 {
    var s: vec2f = vec2f(7.13,0.0);
    return 0.571*noise2Z(p,repY)+0.286*noise2Z(p*2.0+s,repY*2.0)+0.143*noise2Z(p*4.0+s*3.0,repY*4.0);
}
fn slotCenterX(z: f32) -> f32 {
    var a: f32 = z*(TAU/PERIOD_Z);
    return 1.313*sin(a)+0.347*cos(2.0*a+0.65)-0.483*sin(3.0*a-0.41)+0.169*cos(5.0*a+0.441);
}

// Pebbles, wind ripples and the washed-out tread share a height field.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(256.0,1.0))/40.0;
    var a: f32 = p.y*(TAU/PERIOD_Z);
    var x: f32 = p.x-slotCenterX(p.y);
    var fan: f32 = fbm3Z(p*vec2f(0.821,0.5),12.0);
    var grit: f32 = noise2Z(p*vec2f(17.0,16.0),384.0);
    var stones: f32 = noise2Z(p*vec2f(7.43,7.0),168.0);
    var rim: f32 = smoothstep(0.37,1.931,abs(x+0.113*sin(4.0*a)));
    var ripple: f32 = sin(a*97.0+2.631*sin(2.1*p.x)+9.11*fan+1.27*stones);
    var dune: f32 = 0.043*sin(3.0*a+1.61*p.x)+0.021*cos(5.0*a-2.471*p.x);
    var height: f32 = dune+0.011*(grit-0.47)+0.141*(fan-0.5)+0.0071*ripple;
    var pebble: f32 = smoothstep(0.711,0.95,stones+0.143*(grit-0.5));
    height += rim*(0.11+0.13*fan)+pebble*(0.017+0.021*rim)*uniforms.strata;
    return vec4f(height,fan,pebble,ripple);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
