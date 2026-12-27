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
    breath: f32,
    curl: f32,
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

// Cumulus field. Convex tops share a softly eroded boundary between
// lobes. Larger lobes shed successively smaller caps in the same wind.
fn caps(p: vec2f) -> f32 {
    var a: f32 = 2.0;
    var b: f32 = 2.0;
    for (var i: i32 = 0; i<9; i++) {
        var c: vec2f = floor(p)+vec2f(f32(i%3),f32(i/3))-vec2f(1.0);
        var q: vec2f = p-c-vec2f(hashCell(vec2i(c)),hashCell(vec2i(c+vec2f(17.0,71.0))));
        var d: f32 = dot(q,q);
        b = min(b,max(a,d));
        a = min(a,d);
    }
    return sqrt(sat(1.0-1.14*a))*(0.73+0.27*smoothstep(0.0,0.39,b-a));
}

fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = pixel/512.0;
    var drift: vec2f = vec2f(cos(fract(uniforms.time)*6.28318530718),sin(fract(uniforms.time)*6.28318530718));
    var f: f32 = fbm(p*7.971);
    var q: vec2f = p*9.471+vec2f(0.713*f,0.44*f);
    var large: f32 = caps(q);
    var small: f32 = caps(q*2.796+vec2f(0.33*f)+drift*0.19);
    var details: f32 = 0.621*caps(q*6.53+drift*0.47)+0.279*noise2(q*16.17)+0.1*noise2(q*21.1-drift);
    return vec4f(f,large,small,details);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
