// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    weathering: f32,
    rain: f32,
    focus: f32,
    lamps: f32,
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


// The inboard ends of the shores and the shell use this same quadratic section.

fn draw(pixel: vec2f) -> vec4f {
    var uv: vec2f = pixel/896.0;
    var rust: f32 = fbm(uv*11.39);
    var coat: f32 = fbm(uv*vec2f(61.711,8.11)+vec2f(0.371*rust));
    var dust: f32 = hashCell(vec2i(floor(pixel)));
    var grit: f32 = noise2(uv*371.1);
    var scale: f32 = smoothstep(0.511,0.613,rust+0.17*(grit-0.5)+0.191*(coat-0.5));
    return vec4f(rust,coat,0.37*dust+0.63*grit,scale*uniforms.weathering);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
