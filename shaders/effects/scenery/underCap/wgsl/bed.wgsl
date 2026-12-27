// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    filaments: f32,
    fluting: f32,
    spread: f32,
    undulation: f32,
    transmission: f32,
    dew: f32,
    veil: f32,
    focus: f32,
    aperture: f32,
    drift: f32,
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

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn runnel(z: f32) -> f32 {
    return -0.67+0.331*sin(z*1.471-2.311)+0.159*cos(z*3.319+0.197)+0.151*sin(z*0.473);
}
fn brook(p: vec2f) -> f32 {
    var side: f32 = abs(p.x-runnel(p.y));
    return side-0.093-0.077*sin(3.137*p.y)-0.091*cos(1.731*p.y);
}
// Variable-radius moss hummocks. Model each dome before adding the
// shorter pile so that their rims step in front of one another.
fn cushion(q: vec2f) -> vec2f {
    var c: vec2f = floor(q);
    var high: f32 = 0.0;
    var age: f32 = 0.0;
    for (var j: i32 = 0; j<9; j++) {
        var k: vec2f = c+vec2f(f32(j%3),f32(j/3))-vec2f(1.0);
        var v: f32 = hashCell(vec2i(k));
        var u: f32 = hashCell(vec2i(k+vec2f(17.0,11.0)));
        var w: f32 = hashCell(vec2i(k+vec2f(31.0,19.0)));
        var x: vec2f = q-k-vec2f(0.211)-0.57*vec2f(v,u);
        x.y *= 0.711+0.591*u;
        var r: f32 = 0.331+0.437*w;
        var d: f32 = (r*r-dot(x,x))*(0.491+0.811*v);
        if (d>high) { high=d; age=w; }
    }
    return vec2f(sqrt(high),age);
}
fn draw(pixel: vec2f) -> vec4f {
    // Preserve the original samples and coarsen only the outer banks.
    var indexXZ: vec2f = pixel-vec2f(128.0,768.0);
    var side: f32 = max(0.0,abs(indexXZ.x-448.0)-447.5);
    var dx: f32 = 0.137*sign(indexXZ.x-448.0)*side*side;
    var dz: f32 = 0.577*sq(max(0.0,indexXZ.y-719.5))-0.019*sq(max(0.0,-511.5-indexXZ.y));
    var p: vec2f = vec2f((indexXZ.x+dx-448.0)*0.0167,(indexXZ.y+dz)*0.0247-1.07);
    var rear: f32 = smoothstep(1.071,2.84,-p.y);
    var fine: f32 = fbm(p*7.83);
    var patchy: f32 = fbm(p*vec2f(1.97,1.317));
    var chips: f32 = noise2(39.11*p);
    var warp: vec2f = vec2f(patchy-0.471,fine-0.431);
    var channel: f32 = brook(p)+warp.x*0.211+0.071*warp.y;
    channel -= rear*(0.069+0.063*sin(1.23*p.y));
    var bank: f32 = smoothstep(-0.17,0.81,channel);
    var rise: f32 = smoothstep(-0.131,1.711,channel);
    var m: vec2f = cushion(vec2f(2.491*p.x+0.731*p.y,2.197*p.y-0.491*p.x)+0.371*warp);
    var hollow: f32 = bell((p.x-1.61)*1.091)*bell((p.y-4.43)*1.37);
    var rock: f32 = (0.191+0.211*patchy)*m.x+0.139*(fine-0.477)+0.037*(chips-0.5);
    var h: f32 = 0.023+0.311*rise+0.187*bank;
    h += (0.147*sin(p.y*1.317)+0.379*(patchy-0.517))*rise;
    h += rock*(0.341+0.659*bank);
    h += 0.079*bank*sq(sin(p.y*2.13+p.x));
    h += 0.107*bell((p.x-0.73)*2.17)*bell((p.y-3.47)*1.631);
    h += 0.19*hollow;
    h -= 0.471*(1.0-smoothstep(0.93,2.47,p.y));
    h -= 0.059*bell((p.x+0.597)*1.17)*bell((p.y-2.97)*1.37);
    h += 0.471*rear;
    return vec4f(h,patchy,m.x,bank);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
