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
// Side elevation. A worn bench at the water line is undercut
// independently of the fluted dry wall and collapsed grass edge.
fn draw(pixel: vec2f) -> vec4f {
    var z: f32 = (pixel.y-1.0)/32.0;
    var y: f32 = pixel.x/32.0-1.0;
    var a: f32 = TAU*z/PERIOD_Z;
    var coast: f32 = inshore(z);
    var bed: f32 = strata(vec3f(coast,y,z));
    var joint: f32 = z+0.33*sin(6.0*a)+0.081*y+0.139*alongNoise(vec2f(y,z),89.0);
    var seam: f32 = abs(fract(18.0*joint/PERIOD_Z)-0.5);
    var pier: f32 = alongNoise(vec2f(y*0.047,joint),23.0);
    var groove: f32 = abs(alongNoise(vec2f(y*0.11,joint),57.0)-0.43);
    var flute: f32 = 1.031*(pier-0.5)+0.447*smoothstep(0.17,0.48,seam);
    flute += 0.179*(1.0-smoothstep(0.017,0.131,groove));
    var cleft: f32 = 1.17*bell(1.17*(cove(z)-7.271))+1.611*bell(1.47*(cove(z)+5.0));
    var band: f32 = alongNoise(vec2f(5.1*bed+41.0,z),41.0);
    var block: f32 = alongNoise(vec2f(y+2.47,z),101.0);
    var grit: f32 = alongNoise(vec2f(y+block*0.21,z),249.0);
    var lump: f32 = 0.27*(block-0.5)+0.117*(grit-0.5)+0.131*(band-0.5);
    var height: f32 = 6.081+0.526*sin(3.0*a-1.31)+0.79*sin(2.0*a-2.17);
    height -= 2.671*bell(0.39*(cove(z)+10.7));
    height += 0.63*(pier-0.5)+0.38*(alongNoise(vec2f(3.89,z),65.0)-0.5);
    var cap: f32 = smoothstep(height-0.71,height+0.191,y);
    var foot: f32 = 0.371*bell((y-0.391)*2.93)-0.17*bell((y-0.061)*9.0);
    var x: f32 = coast+flute+cleft+foot+lump+0.057*y;
    x += cap*((0.31+0.34*uniforms.turf)*block+0.119)-0.321*smoothstep(1.37,3.71,y);
    return vec4f(x,height-0.43*cleft,flute+cleft,grit);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
