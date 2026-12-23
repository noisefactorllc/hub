// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    surf: f32,
    sunlight: f32,
    chalk: f32,
    turf: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 48.0;
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hash21(vec2i(i)),hash21(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hash21(vec2i(i+vec2f(0.0,1.0))),hash21(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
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

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }

fn mappedNoise(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(vec2i(vec2f(i.x,y0))),hash21(vec2i(vec2f(i.x+1.0,y0))),u.x),
               mix(hash21(vec2i(vec2f(i.x,y1))),hash21(vec2i(vec2f(i.x+1.0,y1))),u.x),u.y);
}


fn alongNoise(p: vec2f, cycles: f32) -> f32 {
    return mappedNoise(p*(cycles/PERIOD_Z),cycles);
}
fn cove(z: f32) -> f32 { return wrapMod(z+9.0,PERIOD_Z)-24.0; }
fn strata(p: vec3f) -> f32 {
    var z: f32 = TAU*(p.z/PERIOD_Z);
    return p.y+0.187*sin(z*2.0+0.241*p.x)+0.016*p.x+0.056*sin(0.91*p.x+3.0*z);
}
fn inshore(z: f32) -> f32 {
    var a: f32 = z*(TAU/PERIOD_Z);
    return 0.17+0.89*sin(3.0*a-1.1)+1.11*sin(2.0*a+0.13)-1.171*bell(0.61*(cove(z)-13.0))-3.971*bell(0.41*(cove(z)+10.5));
}
// Wave sorted shingle. Break each chalk fall into irregular buttressed
// blocks, with smaller fragments wedged between the larger stones.
fn debris(p: vec2f, cells: f32) -> f32 {
    var q: vec2f = p*(cells/PERIOD_Z);
    var ij: vec2f = floor(q);
    var uv: vec2f = fract(q);
    var height: f32 = -1.0;
    for (var j: i32 = 0; j<9; j++) {
        var k: vec2f = vec2f(f32(j%3),f32(j/3))-vec2f(1.0);
        var id: vec2f = vec2f(ij.x+k.x,wrapMod(ij.y+k.y,cells));
        var a: f32 = hash21(vec2i(id));
        var b: f32 = hash21(vec2i(id+vec2f(91.0,17.0)));
        var c: vec2f = vec2f(0.157+0.681*a,0.197+0.617*b);
        var v: vec2f = turn(uv-k-c,13.21*a);
        var w: vec2f = abs(v)*vec2f(1.417+0.603*b,1.71+0.59*a);
        var rim: f32 = max(max(w.x,w.y),0.671*w.x+0.73*w.y);
        var h: f32 = (0.439*b+0.521)*sqrt(max(0.0,1.0-rim*rim))-0.921*max(0.0,rim-0.771);
        height = max(height,h+0.11*v.x);
    }
    return max(0.0,height);
}
fn draw(pixel: vec2f) -> vec4f {
    var v: vec2f = (pixel-vec2f(272.0,1.0))/24.0;
    var base: f32 = inshore(v.y);
    var n: f32 = alongNoise(v,38.0);
    var reach: f32 = base-v.x;
    var width: f32 = 1.89+0.911*sin(6.28318531*v.y/24.0-0.37)+0.59*alongNoise(v,19.0);
    var sand: f32 = (width-reach)*0.231+0.091*n;
    var tide: f32 = 1.0-smoothstep(0.31,0.97,reach/width);
    var pass0: f32 = alongNoise(v,17.0);
    var fall: f32 = smoothstep(0.17,0.61,pass0)*smoothstep(-0.77,0.071,sand);
    var raw: f32 = debris(v,89.0);
    var coarse: f32 = raw*(0.597+0.151*uniforms.chalk+0.271*n);
    var grit: f32 = alongNoise(v,379.0);
    var chips: f32 = debris(v+vec2f(0.121,-0.381),249.0);
    var rise: f32 = (0.314*coarse+0.103*chips)*fall+0.13*tide*n;
    rise *= 0.51+0.67*alongNoise(v,43.0);
    var h: f32 = sand+rise+0.021*grit+0.041*(alongNoise(v,179.0)-0.5);
    return vec4f(h,rise,grit,pass0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
