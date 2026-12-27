// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    turquoise: f32,
    sunlight: f32,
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
    for (var i: i32 = 0; i < 5; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn phase() -> f32 { return fract(uniforms.time)*6.28318530718; }

fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = pixel/896.0;
    var t: f32 = phase();
    var vein: f32 = fbm(p*11.731);
    var grit: f32 = fbm(p*61.931+vec2f(1.411*vein));
    var sand: f32 = hashCell(vec2i(floor(pixel)));
    var cell: vec2f = p*21.17+vec2f(0.719*vein+sin(21.31*p.y+t)*0.211,0.411*grit);
    var f: vec2f = fract(cell);
    var first: f32 = 9.0;
    var second: f32 = 9.0;
    for (var y: i32 = -1; y<2; y++) {
        for (var x: i32 = -1; x<2; x++) {
            var k: vec2f = vec2f(f32(x),f32(y));
            var q: vec2f = k+floor(cell);
            var delta: vec2f = k+vec2f(0.5)+0.421*sin(vec2f(hashCell(vec2i(q)),hashCell(vec2i(q+vec2f(11.31))))*19.17+vec2f(t,t*2.0))-f;
            var d: f32 = dot(delta,delta);
            second = min(second,max(d,first));
            first = min(first,d);
        }
    }
    var line: f32 = 1.0-smoothstep(0.009,0.128,second-first);
    var web: f32 = 1.0-smoothstep(0.0,0.361,second-first);
    return vec4f(vein,grit,sand,line*(0.411+1.43*first)+0.291*web);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
