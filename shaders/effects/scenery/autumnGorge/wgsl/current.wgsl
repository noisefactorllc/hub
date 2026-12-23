// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    rapids: f32,
    maple: f32,
    mist: f32,
    sunbeams: f32,
    leaves: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 36.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}
fn gorgeX(z: f32) -> f32 {
    var a: f32 = z*TAU/PERIOD_Z;
    return 0.71*sin(a)-0.36*cos(2.0*a+0.35)+0.13*cos(4.0*a);
}

fn mappedNoise(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(vec2i(floor((vec2f(i.x,y0))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))),hash21(vec2i(floor((vec2f(i.x+1.0,y0))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))),u.x),
               mix(hash21(vec2i(floor((vec2f(i.x,y1))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))),hash21(vec2i(floor((vec2f(i.x+1.0,y1))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))),u.x),u.y);
}

fn cellAt(p: vec2f) -> vec2i {
    return vec2i(vec2f(clamp(p.x*32.0+224.0,0.0,447.0),clamp(wrapMod(p.y/0.045,800.0),0.0,799.9999)));
}

fn ledge(xz: vec2f) -> f32 {
    return smoothstep(-0.065,0.21,textureLoad(bedTex,cellAt(xz),0).x);
}

// Follow the channel upstream. A split around the obstacle leaves a pair
// of turbulent wakes. On the upstream side the flow piles into a pillow.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = pixel*vec2f(0.03125,0.045)-vec2f(7.0,0.0);
    var rock: f32 = ledge(p);
    var x: f32 = p.x-gorgeX(p.y);
    var t: f32 = TAU*fract(uniforms.time);
    var u: vec2f = vec2f(x,p.y+18.0*fract(uniforms.time));
    var bore: f32 = ledge(p-vec2f(0.0,0.23));
    var spill: f32 = ledge(p+vec2f(0.0,0.26));
    var left: f32 = ledge(p-vec2f(0.18,0.0));
    var right: f32 = ledge(p+vec2f(0.18,0.0));
    var tilt: f32 = 0.084*(right-left);
    u.x += tilt+0.078*sin(4.67*x+u.y*TAU/4.5);
    var turn: f32 = mappedNoise(vec2f(3.26*u.x,1.50*u.y),27.0);
    var trail: f32 = 0.0;
    for (var j: i32 = 0; j<5; j++) {
        var z: f32 = 0.43+0.34*f32(j);
        var s: f32 = x+gorgeX(p.y+z)+0.19*(turn-0.50);
        var l: f32 = ledge(vec2f(s-0.23*z,p.y+z));
        var r: f32 = ledge(vec2f(s+0.23*z,p.y+z));
        trail += (l+r)*(0.173-0.021*f32(j));
    }
    var surge: f32 = sat(bore+0.45*(right+left)-rock*0.33);
    var turbulence: f32 = sat(0.38*(left+right)+spill+trail+0.43*abs(bore-rock));
    var rope: f32 = mappedNoise(vec2f(9.3*u.x+turn*2.4,u.y*2.5),45.0);
    var silk: f32 = mappedNoise(vec2f(18.4*u.x+2.1*rope+turn,u.y*4.0),72.0);
    var swell: f32 = sin(18.0*TAU*p.y/36.0+3.0*t+2.4*sin(x*2.7)+turn);
    var h: f32 = (0.007+0.005*uniforms.rapids)*swell+0.023*(turn-0.48);
    h += (uniforms.rapids*0.63+0.51)*(0.121*surge-0.054*spill+0.069*trail);
    h += (0.021+0.081*turbulence)*(rope*0.76+silk*0.24-0.45);
    var froth: f32 = 0.27*turbulence+0.32*trail+0.18*surge+0.047*rock;
    return vec4f(h,froth,rope,silk);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
