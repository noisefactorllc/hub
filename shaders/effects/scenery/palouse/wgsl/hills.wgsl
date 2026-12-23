// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    twist: f32,
    lightning: f32,
    sunbreak: f32,
    wind: f32,
    focus: f32,
    motes: f32,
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

fn sq(a: f32) -> f32 { return a*a; }

// The wheel pair, crop buffers and the eroded clay all follow this meander.
fn lane(p: vec2f) -> f32 {
    var z: f32 = p.y;
    return p.x+0.397*z+0.011+0.187*z*smoothstep(3.91,9.37,z)-0.21*z*smoothstep(9.1,14.57,z)+0.057*sin(z*1.357);
}
fn rut(p: vec2f) -> f32 {
    return abs(abs(lane(p))-0.441);
}
fn furrow(p: vec2f) -> f32 {
    if (p.y>17.9) { return 0.0; }
    var d: f32 = rut(p);
    var depth: f32 = 0.059+0.008*sin(p.y*6.21+1.6*sin(p.x*10.0));
    return -depth*(1.0-smoothstep(0.104,0.257,d))*(1.0-smoothstep(11.1,17.9,p.y));
}
fn hill(p: vec2f) -> f32 {
    var x: f32 = p.x;
    var z: f32 = p.y;
    var base: f32 = 0.042*sin(0.71*x-0.41*z)-0.041*sin(1.26*z+0.76*x);
    var swell: f32 = exp(-sq(0.17*(x+6.73))-sq(0.31*(z-10.3)));
    base += 0.811*swell-0.431*smoothstep(3.7,12.6,z);
    var valley: f32 = 0.48*sin(0.31*x+0.39*z)+0.391*sin(0.147*x-0.295*z+1.7);
    valley += 0.119*sin(0.611*x+0.781*z+0.91*sin(x*0.36));
    valley += 1.53*(noise2(p*vec2f(0.067,0.137))-0.51)+0.194*(fbm(p*0.17)-0.5);
    var loft: f32 = smoothstep(21.0,56.0,z);
    var h: f32 = mix(base,-2.34+valley+loft*1.226,smoothstep(7.69,15.51,z));
    var ridge: f32 = exp(-sq((z-19.7+0.31*(x-11.9))*0.237)-sq((x-13.1)*0.112));
    h = mix(h,-0.59+0.069*(x-11.6)+0.061*sin(x*0.53),smoothstep(0.0,0.934,ridge));
    return h+furrow(p)+0.012*noise2(p*2.27)-1.26*smoothstep(53.3,67.9,max(abs(x),z));
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(256.0,11.0))*vec2f(0.25,0.19);
    var h: f32 = hill(p);
    var ax: f32 = (hill(p+vec2f(0.086,0.0))-hill(p-vec2f(0.086,0.0)))/0.172;
    var az: f32 = (hill(p+vec2f(0.0,0.086))-hill(p-vec2f(0.0,0.086)))/0.172;
    return vec4f(h,ax,az,0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
