// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunset: f32,
    lightning: f32,
    rain: f32,
    spines: f32,
    wind: f32,
    blossoms: f32,
    petals: f32,
    focus: f32,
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

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn forkX() -> f32 { return 0.335+0.077*sin(tau())+0.116*(cos(tau())-1.0); }

// Each secondary channel starts at a sample of the parent. Evaluate
// the geometry once per elevation instead of once per sky fragment.
fn crack(y: f32, id: f32) -> f32 {
    return fbm(vec2f(y*16.71+id*4.73,67.41*id+0.251*sin(tau())));
}
fn leader(y: f32) -> f32 {
    return forkX()+0.086*y+0.096*(crack(y,0.0)-0.5)+0.0191*(noise2(vec2f(63.1*y,3.1))-0.5)+0.0067*(noise2(vec2f(163.1*y,6.7))-0.5);
}
fn draw(pixel: vec2f) -> vec4f {
    var h: f32 = (pixel.y-0.5)/1248.0;
    var i: f32 = floor(pixel.x);
    var r: f32 = hashCell(vec2i(vec2f(i,5.0)));
    var s: f32 = hashCell(vec2i(vec2f(i,13.5)));
    var k: f32 = hashCell(vec2i(vec2f(i,21.3)));
    var side: f32 = 4.0*fract(i*0.5)-1.0;
    var y: f32 = 0.137+0.299*r;
    var len: f32 = 0.049+0.151*s;
    var v: f32 = (y-h)/len;
    var x: f32 = leader(y);
    var jitter: f32 = 0.181*(crack(h,i)-crack(y,i));
    var bend: f32 = side*len*(0.51+1.46*k);
    var u: f32 = x+bend*v+jitter;
    var gain: f32 = smoothstep(-0.011,0.021,v)*(1.0-smoothstep(0.28,1.0,v));
    if (i == 0.0) { return vec4f(leader(h),1.0,0.0,0.0); }
    var small: f32 = (u-x)*1.39-0.141*(crack(h,i+6.0)-crack(y,i+6.0));
    return vec4f(u,gain,x+small,gain*0.21);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
