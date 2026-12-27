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
    scan: f32,
    ion: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var fieldSampler: sampler;
@group(0) @binding(2) var landTex: texture_2d<f32>;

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

fn fbm4(q: vec2f) -> f32 {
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
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

fn landAt(p: vec2f) -> vec4f {
    let uv = vec2f(p.x/(2.619*(p.y+4.0))+0.5,log(max(0.0001,1.0+p.y/4.0))/2.917);
    let q = clamp(uv*vec2f(1024.0,704.0)-vec2f(0.5),vec2f(0.0),vec2f(1022.999,702.999));
    let i = vec2i(q);
    let f = fract(q);
    return mix(mix(textureLoad(landTex,i,0),textureLoad(landTex,i+vec2i(1,0),0),f.x),
               mix(textureLoad(landTex,i+vec2i(0,1),0),textureLoad(landTex,i+vec2i(1,1),0),f.x),f.y);
}
// Plant the rushes in the moss, thinning the cover on bare rock.
// At a fixed root the height and lean survive every camera move.
fn draw(pixel: vec2f) -> vec4f {
    var id: vec2f = floor(pixel);
    var seed: f32 = hashCell(vec2i(id));
    var x: f32 = (id.x-23.87+0.71*seed)*0.719;
    var z: f32 = 0.577+0.439*id.y+0.338*hashCell(vec2i(id+vec2f(141.0,231.0)));
    var bed: vec4f = landAt(vec2f(x,z));
    var cluster: f32 = noise2(vec2f(x,z)*1.09);
    var density: f32 = smoothstep(0.211,0.731,0.463*cluster+0.319*bed.z+0.473*seed);
    var h: f32 = (0.11+0.431*density)*(1.0-0.84*bed.y)*smoothstep(-0.061,0.017,bed.x);
    h *= 0.533+0.517*hashCell(vec2i(id+vec2f(7.0,13.0)));
    h *= 1.0+0.263*(1.0-smoothstep(3.0,6.3,z))*smoothstep(0.67,2.37,abs(x));
    return vec4f(x,bed.x-0.046,z,h);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
