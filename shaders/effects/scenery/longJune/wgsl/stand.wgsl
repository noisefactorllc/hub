// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    bloom: f32,
    sunset: f32,
    motes: f32,
    focus: f32,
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

fn bell(x: f32) -> f32 { return exp(-x*x); }
fn cp(q: f32) -> f32 { return 6.28318530718*fract(q/24.0); }
fn tile(p: vec2f, count: vec2f) -> f32 {
    var l: vec2f = floor(p);
    var f: vec2f = fract(p);
    f *= f*(vec2f(3.0)-2.0*f);
    var a: vec2f = l-count*floor(l/count);
    var b: vec2f = a+vec2f(1.0);
    b -= count*floor(b/count);
    return mix(mix(hashCell(vec2i(a)),hashCell(vec2i(vec2f(b.x,a.y))),f.x),
               mix(hashCell(vec2i(vec2f(a.x,b.y))),hashCell(vec2i(b)),f.x),f.y);
}

fn flank(v: f32) -> f32 { return step(0.0,v)*2.0-1.0; }
fn pathX(z: f32) -> f32 {
    var k: f32 = 0.628318531*z;
    return 0.274*sin(k)+0.084*sin(2.0*k-0.79);
}
fn soilAt(x: f32) -> f32 { return 0.061*x+0.041*abs(x); }
// Precompute the height, broken colour and individual lean of every
// stand in the repeating meadow. An irregular edge follows the track.
fn draw(pixel: vec2f) -> vec4f {
    var id: vec2f = floor(pixel);
    var x: f32 = (pixel.x-512.0)/32.0;
    // The outlying columns also supply the transverse runs, whose
    // path margin is evaluated at their own world-space roots.
    var rowSeed: f32 = hashCell(vec2i(vec2f(71.0,id.y)));
    var z: f32 = (id.y+0.37+0.251*rowSeed)/6.0;
    var a: f32 = hashCell(vec2i(id));
    var b: f32 = hashCell(vec2i(id+vec2f(39.0,91.0)));
    var s: f32 = hashCell(vec2i(id+vec2f(61.0,33.0)));
    var uv: vec2f = vec2f(x,z)*0.1;
    var shrub: f32 = tile(uv*13.0,vec2f(13.0));
    var herb: f32 = tile(uv*37.0,vec2f(37.0));
    var margin: f32 = abs(x-pathX(z))+0.083*(herb-0.5)+0.079*(shrub-0.5);
    var h: f32 = (0.073+0.299*a+0.357*shrub+0.169*b*b)*smoothstep(0.071,0.527,margin);
    var bend: f32 = 0.067*(s-0.5)+0.021*(b-0.5);
    var shade: f32 = 0.073+0.63*sq(b)+0.47*sq(herb)+0.49*sq(shrub);
    return vec4f(h,bend,shade,s);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
