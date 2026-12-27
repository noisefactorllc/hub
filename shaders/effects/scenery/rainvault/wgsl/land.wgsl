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
    wind: f32,
    runnel: f32,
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

// The creek crosses the fallen shelf before bending toward the clearing.
fn sq(a: f32) -> f32 { return a*a; }

fn course(z: f32) -> f32 {
    return 0.18*z+0.032*z*z/(1.0+0.054*z)+0.37*sin(z*0.91-0.6)-0.38;
}

fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(207.0,32.0))*0.033;
    var seam: f32 = fbm(p*1.4);
    var gravel: f32 = fbm(p*13.1);
    var x: f32 = abs(p.x-course(p.y));
    var shore: f32 = x-1.13+(seam-0.5)*0.55+0.21*sin(p.y*1.8);
    var rise: f32 = smoothstep(-0.17,1.63,shore);
    var bed: f32 = -0.182+0.013*p.y+0.093*(seam-0.5);
    var h: f32 = bed+rise*(0.52+0.47*seam);
    h += (gravel-0.41)*(0.079+0.037*rise);
    // Each gravel bar is built from rounded caps sunk in the creek bed.
    var grid: vec2f = p*vec2f(4.21,5.13);
    var cell: vec2f = floor(grid);
    var cap: f32 = 0.0;
    for (var j: i32 = 0; j<9; j++) {
        var ij: vec2f = cell+vec2f(f32(j%3),f32(j/3))-vec2f(1.0);
        var seed: f32 = hashCell(vec2i(ij));
        var pivot: vec2f = ij+vec2f(0.23)+0.54*vec2f(seed,hashCell(vec2i(ij+vec2f(73.0))));
        var delta: vec2f = grid-pivot;
        var shape: f32 = max(0.0,sq(0.23+0.43*seed)-dot(delta,delta));
        cap = max(cap,shape);
    }
    h += (0.213*sqrt(cap)-0.016)*(1.0-rise);
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var bend: f32 = noise2(p*vec2f(4.1,1.71)+vec2f(sin(t),cos(t))*0.391);
    var riffle: f32 = 0.33+smoothstep(-0.171,0.013,h);
    var bar: f32 = noise2(p*vec2f(1.37,2.91)+0.36*vec2f(cos(t),sin(t)));
    var phase: f32 = 9.71*p.y+5.87*bend+1.31*p.x+5.0*t+4.1*bar;
    var crossFlow: f32 = 15.7*p.x-8.31*p.y+5.73*bend-3.0*t+5.1*bar;
    var wave: f32 = 0.082*uniforms.runnel+riffle*(0.0027*sin(phase)+0.0019*cos(crossFlow));
    wave += 0.0047*cos(3.7*p.y+0.64*p.x+2.0*t+2.9*bar);
    return vec4f(h,wave,gravel,seam);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
