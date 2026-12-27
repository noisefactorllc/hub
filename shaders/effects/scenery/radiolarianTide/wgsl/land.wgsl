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
    spines: f32,
    swell: f32,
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

// Fractured basalt benches rising out of a shallow tidal channel.
// Pass both surfaces to the same intersection solver.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(320.0,86.0))*0.084;
    var t: f32 = fract(uniforms.time)*6.28318530718;
    var massif: f32 = fbm(p*0.571);
    var split: f32 = noise2(p*vec2f(2.37,1.31)+vec2f(massif));
    var chip: f32 = noise2(p*5.71);
    var rib: f32 = abs(split-0.5);
    var vein: f32 = smoothstep(0.027,0.113,rib);
    var bank: f32 = -p.x-1.73-0.247*p.y+1.23*(massif-0.45)+0.43*sin(p.y*1.57);
    var ridge: f32 = smoothstep(-0.41,2.43,bank)*smoothstep(-0.81,2.51,p.y);
    var spit: f32 = smoothstep(0.13,0.91,massif+0.23*split);
    var outcrop: f32 = exp(-sq((p.x-3.71)*0.831)-sq((p.y-3.19)*1.17));
    outcrop += 0.49*exp(-sq((p.x+0.49)*0.57)-sq((p.y-8.51)*1.23));
    outcrop += 0.419*exp(-sq((p.x+1.85)*1.39)-sq((p.y-1.46)*1.61));
    var rock: f32 = 0.19+massif+0.33*vein+0.39*chip;
    var slab: f32 = 0.19*floor(5.3*massif+2.1*split)+0.11*chip;
    var sea: f32 = 0.294*smoothstep(1.73,5.71,abs(p.x-0.47))+0.213*smoothstep(7.8,10.1,p.y);
    var stone: f32 = -0.479+0.39*massif+0.13*vein+0.07*chip+sea*(slab-0.19);
    stone += 0.23*smoothstep(-0.75,0.21,bank)+ridge*(1.21*slab+rock);
    stone -= 0.449*smoothstep(0.37,0.97,p.y*-1.0);
    stone += 0.973*outcrop*spit;
    stone = min(stone,3.94);
    var eddy: vec2f = vec2f(cos(2.0*t),sin(2.0*t));
    var ripple: f32 = noise2(p*vec2f(2.7,6.1)+0.9*eddy);
    var breakers: f32 = smoothstep(7.1,23.1,p.y);
    var wave: f32 = 0.065+(0.57+uniforms.swell)*(0.012*sin(dot(p,vec2f(0.9,4.1))+3.0*t)
       +0.0047*cos(dot(p,vec2f(-4.1,9.5))+5.0*t)+0.006*ripple
       +breakers*(0.093*sin(p.y*2.71+0.82*sin(p.x)+6.0*t)+0.13*massif));
    return vec4f(stone,wave,ripple,massif);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
