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
fn modeAt(v: vec2f, k: vec2f, phi: f32, amplitude: f32, steep: f32) -> vec3f {
    var u: vec2f = k*vec2f(0.523598776,0.130899694);
    var a: f32 = dot(v,u)+phi;
    var s: f32 = sin(a);
    var peak: f32 = 1.0+2.0*steep*s;
    return amplitude*vec3f(s+steep*(s*s-0.5),u*cos(a)*peak);
}
// Atlantic rollers cross the cove at a shallow angle. Return swells
// travel into the dominant train, breaking up the specular streaks.
fn draw(pixel: vec2f) -> vec4f {
    var v: vec2f = (pixel-vec2f(1.0))/32.0;
    var t: f32 = tau();
    // Bend the front over a shoal. Transport its slope through the
    // same coordinate change so the normal follows the curved crest.
    var shoal: vec3f = modeAt(v,vec2f(1.0,2.0),0.091*sin(t)+0.81,0.691,0.0);
    shoal += modeAt(v,vec2f(-1.0,5.0),t-1.33,0.241,0.0);
    var bank: vec2f = vec2f(v.x,v.y+shoal.x);
    var w: vec3f = modeAt(bank,vec2f(2.0,-14.0),-2.0*t,0.086,0.29);
    w += modeAt(bank,vec2f(1.0,-19.0),-3.0*t+0.571,0.051,0.17);
    w = vec3f(w.x,w.yz+w.z*shoal.yz);
    w += modeAt(v,vec2f(-1.0,-9.0),-t+1.157,0.037,0.161);
    w += modeAt(v,vec2f(-3.0,11.0),-2.0*t+1.517,0.021,0.171);
    w += modeAt(v,vec2f(-7.0,19.0),4.0*t+0.951,0.014,0.171);
    w += modeAt(v,vec2f(5.0,-31.0),-4.0*t,0.011,0.131);
    w += modeAt(v,vec2f(-7.0,-42.0),-5.0*t+2.711,0.008,0.091);
    w += modeAt(v,vec2f(6.0,-67.0),-6.0*t,0.0061,0.131);
    w += modeAt(v,vec2f(13.0,-111.0),-8.0*t+0.317,0.0037,0.091);
    w += modeAt(v,vec2f(-32.0,-43.0),7.0*t,0.0021,0.113);
    w *= 0.17+0.641*uniforms.surf;
    return vec4f(w,0.5+0.5*sin(dot(v,vec2f(31.4159265,-12.304571))+11.13*w.x+7.0*t));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
