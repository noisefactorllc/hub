// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    rain: f32,
    lanterns: f32,
    mist: f32,
    wind: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }
fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}

fn pathX(z: f32) -> f32 {
    var a: f32 = z*(TAU/PERIOD_Z);
    return 0.807*sin(a+0.21)-0.339*cos(2.0*a+0.32)+0.16*sin(3.0*a-1.13);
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

// Cut each slab against the bisectors to its neighbours, then break
// the arris and lower the recessed mortar into the drainage bed.
fn slate(p: vec2f) -> vec3f {
    var uv: vec2f = p*vec2f(2.19,2.75);
    var i: vec2f = floor(uv);
    var f: vec2f = fract(uv);
    var best: vec2f = vec2f(9.0);
    var value: f32 = 0.0;
    for (var j: i32 = 0; j<9; j++) {
        var q: vec2f = vec2f(f32(j%3),f32(j/3))-vec2f(1.0);
        var id: vec2f = vec2f(i.x+q.x,wrapMod(i.y+q.y,66.0));
        var center: vec2f = vec2f(hash21(vec2i(floor((id)*vec2f(71.0,83.0)+vec2f(4.0,3.0)))),hash21(vec2i(floor((id+vec2f(12.0,31.0))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))));
        var d: vec2f = q+vec2f(0.081)+center*0.838-f;
        var dsq: f32 = dot(d,d);
        if (dsq<best.x) {
            best = vec2f(dsq,best.x);
            value = hash21(vec2i(floor((id+vec2f(33.0,81.0))*vec2f(71.0,83.0)+vec2f(4.0,3.0))));
        } else { best.y = min(best.y,dsq); }
    }
    best = sqrt(best);
    return vec3f(best.y-best.x,value,best.x);
}

fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = pixel*vec2f(0.01875,0.025)-vec2f(6.0,0.0);
    var x: f32 = abs(p.x-pathX(p.y));
    var a: f32 = mappedNoise(p*vec2f(0.81,0.75),18.0);
    var b: f32 = mappedNoise(p*vec2f(2.95,3.25),78.0);
    var grit: f32 = mappedNoise(p*vec2f(16.7,16.0),384.0);
    var ground: f32 = 0.081*sin(p.y*TAU/12.0);
    if (x<1.51) {
        var tile: vec3f = slate(p+vec2f(0.024*b,0.031*grit));
        var joint: f32 = smoothstep(0.019,0.103,0.77*tile.x+0.025*grit);
        var wet: f32 = sat(0.94+0.65*b-0.57*tile.y-0.76*a);
        var relief: f32 = 0.012*tile.y-0.012*tile.z+0.025*joint;
        var curb: f32 = smoothstep(1.31,1.35,x);
        if (x>1.346) {
            joint = smoothstep(0.01,0.086,abs(fract(p.y*2.0)-0.5));
            relief = 0.042+0.014*joint-0.031*smoothstep(1.46,1.51,x);
        }
        return vec4f(ground+relief+0.007*grit+0.012*b,joint,tile.y,wet*(1.0-curb));
    }
    var bank: f32 = smoothstep(1.66,2.46,x);
    var ramp: f32 = smoothstep(2.24,5.93,x);
    var d: f32 = 0.41*a+0.46*b+0.23*grit;
    var drainage: f32 = -0.053-0.015*b;
    var stone: f32 = smoothstep(0.42,0.87,d);
    var height: f32 = drainage+bank*(0.18+0.32*d+0.29*stone)+ramp*(0.61+1.57*a+0.91*b);
    return vec4f(ground+height,stone,a,d);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
