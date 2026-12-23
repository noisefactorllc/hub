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
// The rim and the faces are separate fields. Successive chalk beds
// fracture at different depths and the tunnel narrows toward its vault.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(432.0,32.0))/32.0;
    var x: f32 = p.x;
    var y: f32 = p.y;
    var seam: f32 = 0.157*noise2(p*1.21)+0.17*noise2(p*0.941);
    var split: f32 = noise2(vec2f(x*2.31+0.111*y+seam,y*0.231));
    var gap: f32 = 1.0-smoothstep(0.013,0.173,abs(split-0.571));
    var flint: f32 = strata(vec3f(x,y,13.49));
    var bed: f32 = noise2(vec2f(x*0.619,flint*8.571));
    var w: f32 = 0.32*(fbm(p*1.17)-0.5)+0.061*(bed-0.5)+0.121*(noise2(p*7.39)-0.5);
    var cap: f32 = 6.871+0.151*(x+6.37)+0.131*sin(1.077*x-1.611)+0.49*w+0.147*split;
    var foot: f32 = 0.179*bell(3.73*(y-0.41))-0.317*bell(y*3.31);
    var face: f32 = -10.061+0.161*y+0.651*smoothstep(3.17,5.39,y)+foot;
    var frame: f32 = max(face-x,y-cap);
    var narrow: f32 = 2.081-0.421*smoothstep(0.0,2.31,y);
    var center: f32 = -5.637-0.144*y+0.131*cos(1.311*y);
    var arch: vec2f = vec2f((x-center)/narrow,max(0.0,y-1.227)/2.511);
    var bore: f32 = (1.0-length(arch))*1.57+0.147*bell(3.171*(y-0.411));
    var edge: f32 = max(frame,bore)+w*(0.771+0.37*uniforms.chalk);
    var thrust: f32 = 0.183*(x+8.73)+0.131*sin(x*1.77+0.091*y);
    var recessed: f32 = 0.461*gap*smoothstep(2.871,5.81,y);
    var front: f32 = -1.697-thrust+0.231*split+recessed+foot*0.87+0.051*y;
    var back: f32 = 1.697+0.231*(x+7.17)+0.31*sin(x*2.11);
    return vec4f(edge,front+w,back-w,cap-y);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
