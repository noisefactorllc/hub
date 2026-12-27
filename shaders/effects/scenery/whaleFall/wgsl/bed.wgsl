// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    erosion: f32,
    vents: f32,
    current: f32,
    plumes: f32,
    sunlight: f32,
    focus: f32,
    snow: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sq(a: f32) -> f32 { return a*a; }

fn spine(z: f32) -> f32 {
    return 3.931*cos(0.143*z+0.271)-2.031;
}
fn trench(z: f32) -> f32 {
    return -0.024*z+0.127*sin(1.237*z);
}

// An intertidal colony, indexed on a staggered and sheared lattice.
// The hinge lifts one end out of the sand. Keep each valve inside its cell.
fn valve(q: vec2f) -> vec4f {
    var pos: vec2f = vec2f(7.31*q.x+1.93*q.y,4.139*q.y-0.531*q.x);
    pos.x += 0.5*floor(pos.y);
    var id: vec2f = floor(pos);
    var seed: f32 = hashCell(vec2i(id));
    var s: f32 = hashCell(vec2i(id+vec2f(31.0,171.0)));
    var f: vec2f = fract(pos)-vec2f(0.5);
    var v: f32 = (f.y-0.047*(s-0.5))*2.13;
    var u: f32 = (f.x+0.103*v*(seed-0.5)+0.111*(s-0.5))/(0.247+0.121*seed+0.053*v);
    var h: f32 = max(0.0,1.0-u*u-v*v);
    return vec4f(u,v,seed,sqrt(h)*(0.517+0.43*seed+0.237*v));
}

fn draw(pixel: vec2f) -> vec4f {
    // The opposed depth grids meet at the near edge of the original bed.
    // Extend the outer columns progressively without shifting the inner samples.
    var row: f32 = pixel.y-768.0;
    var track: f32 = 2.0*exp(abs(row)*0.00489)-3.1;
    var z: f32 = track;
    if (row<0.0) { z = -track-2.2; }
    var col: f32 = pixel.x-640.0;
    var side: f32 = max(0.0,abs(col)-383.5);
    col += sign(col)*side*side/(261.0-side);
    var x: f32 = col*(0.0123+0.0041*track);
    var q: vec2f = vec2f(x,z);
    var bed: f32 = fbm(q*1.169);
    var shelf: f32 = smoothstep(2.171,4.611,abs(x-spine(z)+0.111*z));
    var rubble: f32 = noise2(q*5.77);
    var grit: f32 = noise2(q*37.71);
    var rock: f32 = 0.847*sq(bed)+0.102*rubble+0.061*sq(grit);
    var stone: f32 = 1.0-smoothstep(0.131,0.452,abs(x-spine(z)));
    stone *= 1.0-smoothstep(4.55,8.13,-z);
    var h: f32 = trench(z)+0.105*(bed-0.5)+0.007*grit+0.034*rubble;
    h += (0.177+1.021*shelf)*(1.0-0.87*stone)*rock-0.117;
    var shoal: f32 = smoothstep(0.381,0.679,noise2(q*2.731))*(0.037+0.057*rubble);
    h += shoal*(1.0-stone);
    var ribField: f32 = abs(x-spine(z));
    var coast: f32 = abs(x+0.217*z-0.071);
    var bank: f32 = smoothstep(1.357,2.217,coast+0.437*(bed-0.51));
    var patchwork: f32 = noise2(q*1.97+vec2f(17.1));
    var shoalZone: f32 = max(bank,0.971*smoothstep(0.371,0.87,ribField)*smoothstep(0.417,0.931,patchwork));
    var gathered: f32 = shoalZone*(1.0-smoothstep(5.41,8.31,z))*smoothstep(0.137,0.397,patchwork);
    gathered *= 1.0-smoothstep(9.91,15.37,-z);
    var ripples: f32 = sin(31.411*z+7.911*bed+1.91*x+2.7*sin(2.1*x+0.81*z));
    h += 0.017*ripples*(1.0-shoalZone);
    h += 0.161*bank*patchwork;
    if (gathered>0.001) {
        var pod: vec4f = valve(q);
        h += gathered*(0.121*pod.w+0.031*grit);
    }
    return vec4f(h,rock+0.371*shoal,gathered,grit);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
