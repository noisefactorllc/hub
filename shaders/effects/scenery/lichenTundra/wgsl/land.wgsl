// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    aurora: f32,
    lichen: f32,
    foliage: f32,
    ripples: f32,
    stars: f32,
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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn wave() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }
fn tile(p: vec2f, count: vec2f) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-count*floor((l+vec2f(0.5))/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor((b+vec2f(0.5))/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn braid(z: f32) -> f32 {
    var a: f32 = cp(z);
    return 0.497*sin(a*2.0-0.97)+0.307*cos(a*3.0+0.913)-0.533*sin(a-0.56);
}

fn camera() -> vec3f {
    var t: f32 = wave();
    var z: f32 = fract(uniforms.travel)*24.0;
    var x: f32 = 0.617*braid(z+1.33)+2.511*(uniforms.drift-0.5)+0.147*sin(t);
    var h: f32 = 1.313+0.719*(uniforms.altitude-0.5)+0.079*cos(cp(z)*2.0-1.681);
    return vec3f(x,h,z);
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = wave();
    var tall: f32 = 1.0-smoothstep(0.67,1.537,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,1.211*uniforms.resolution.x);
    p = turn(p,0.0091*sin(t*2.0+0.37));
    var yz: vec2f = turn(vec2f(p.y,1.031-0.193*tall),0.073+0.097*(uniforms.altitude-0.51)+0.014*sin(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.026+0.057*tall-0.039*sin(t+0.71)+0.101*(uniforms.drift-0.5));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
fn anchor() -> f32 { return floor(camera().z*32.0); }
// Two cuts through a gravel outwash fan reunite below the moraine.
// Hummocks, rock caps and the thinner mats below them share one surface.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(576.0,-anchor()))/32.0;
    var a: f32 = cp(p.y);
    var x: f32 = p.x;
    var big: f32 = tile(p*vec2f(0.829,0.75),vec2f(256.0,18.0));
    var rise: f32 = tile(p*2.0+vec2f(2.31*big),vec2f(256.0,48.0));
    var mat: f32 = tile(p*vec2f(4.19,4.0)+vec2f(big,rise),vec2f(512.0,96.0));
    var tuft: f32 = tile(p*11.0,vec2f(1024.0,264.0));
    var grit: f32 = hashCell(vec2i(vec2f(floor(pixel.x),floor(fract(p.y/24.0)*768.0))));
    var bend: f32 = braid(p.y);
    var split: f32 = 1.271+1.037*cos(a-0.119)+0.271*sin(2.0*a+0.713);
    var left: f32 = bend-split-0.411*sin(2.0*a-0.447);
    var right: f32 = 0.717*bend+split+0.389*sin(3.0*a);
    var sweep: f32 = 0.577*sin(3.0*a+0.341)+0.243*cos(5.0*a);
    left += sweep;
    right += sweep;
    var cut: f32 = min(abs(x-left)-(0.719+0.137*sin(a*3.0)),abs(x-right)-(0.663-0.137*cos(2.0*a)));
    var edge: f32 = cut+(big-0.5)*0.337+(rise-0.5)*0.159+0.041*(mat-0.5);
    var dry: f32 = smoothstep(-0.157,0.297,edge);
    var hill: f32 = 0.033+0.123*big+0.063*rise+0.043*sq(mat);
    hill += 0.097*bell((x-bend)*1.761)*smoothstep(0.71,1.19,split);
    hill += 0.117*sq(sin(0.57*x+a))*smoothstep(3.0,9.0,abs(x));
    var nest: f32 = sat(0.51*big+0.31*mat+0.209*tuft);
    var rock: f32 = smoothstep(0.769,0.881,0.613*rise+0.359*mat+0.067*tuft);
    var stone: f32 = sqrt(rock)*0.093+0.013*tuft;
    var zone: f32 = tile(p*vec2f(1.77,1.75)+vec2f(3.17,5.23),vec2f(1024.0,42.0));
    var frost: f32 = smoothstep(0.657-0.173*uniforms.lichen,0.799-0.173*uniforms.lichen,0.621*zone+0.196*mat+0.211*tuft);
    var cranberry: f32 = smoothstep(0.553-0.097*uniforms.foliage,0.817-0.137*uniforms.foliage,nest+0.091*cos(x*3.073-a*2.0+0.53)+0.131*bell(length(vec2f(x*1.731,sin(a-0.651)*4.71))));
    var moss: f32 = 0.063*frost*uniforms.lichen+0.071*cranberry*uniforms.foliage;
    hill += 0.109*bell((x+0.61)*1.71)*bell(3.31*sin(a-0.713))+0.081*bell(x*1.41)*bell(5.37*sin(a-1.43));
    hill += 0.039*bell((big-0.531)*7.73);
    var y: f32 = mix(-0.193-0.063*big,hill+moss,dry)+stone+0.011*(grit-0.5);
    return vec4f(y,frost,cranberry,rock);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
