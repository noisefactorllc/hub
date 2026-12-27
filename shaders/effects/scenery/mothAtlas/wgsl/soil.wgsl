// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    flight: f32,
    wingbeat: f32,
    silkTint: f32,
    lanterns: f32,
    mist: f32,
    ripples: f32,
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

fn polarity(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }

fn site(coord: vec2f) -> vec2f {
    return (coord-vec2f(384.0,12.0))*0.0546875;
}
fn bank(p: vec2f) -> f32 {
    var meander: f32 = 0.409*sin(1.117*p.y+0.17)*smoothstep(1.21,5.97,p.y);
    var x: f32 = abs(p.x+0.071*sin(2.11*p.y+0.029*p.x)+meander);
    var coast: f32 = x-0.613-0.087*sin(p.y*1.761)+0.074*cos(p.y*4.81);
    var h: f32 = 0.413*coast+0.429*max(0.0,x-1.37);
    h += smoothstep(0.87,3.97,x)*smoothstep(1.91,6.71,p.y)*(0.37+0.917*noise2(p*0.57));
    h += 0.071*noise2(p*vec2f(6.77,19.53))*smoothstep(0.417,1.391,x);
    var rocks: f32 = noise2(p*vec2f(3.367,2.714))+0.43*noise2(p*11.91);
    var steppe: f32 = 0.073*exp(-sq((p.y-4.019+0.173*sin(p.x*6.97))*3.71));
    h += steppe*(0.63+0.79*rocks);
    // The banks crest under the tree roots and level out behind them.
    h = min(h,2.47+0.391*noise2(p*0.717));
    return h+0.306*(rocks-0.697)+0.041*cos(5.81*x+2.311*p.y);
}

// One world-space height field anchors both creek banks and their reflections.
fn draw(pixel: vec2f) -> vec4f {
    var h: f32 = bank(site(floor(pixel)));
    return vec4f(h,0.0,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
