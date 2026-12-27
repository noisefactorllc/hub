// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    heat: f32,
    glaze: f32,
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



fn draw(pixel: vec2f) -> vec4f {
    var q: vec2f = pixel/960.0;
    var grain: f32 = hashCell(vec2i(floor(pixel)));
    var bone: f32 = fbm(q*19.7);
    var soot: f32 = fbm(q*53.11+vec2f(bone*2.7));
    var st: vec2f = q*197.0+vec2f(0.431*soot);
    var cell: vec2f = floor(st);
    var f: vec2f = fract(st);
    var a: f32 = 5.0;
    var b: f32 = 5.0;
    for (var j: i32 = -1; j<2; j++) {
        for (var i: i32 = -1; i<2; i++) {
            var k: vec2f = vec2f(f32(i),f32(j));
            var r: vec2f = k+vec2f(hashCell(vec2i(cell+k)),hashCell(vec2i(cell+k+vec2f(71.0))))-f;
            var d: f32 = dot(r,r);
            b = min(b,max(a,d));
            a = min(a,d);
        }
    }
    var line: f32 = 1.0-smoothstep(0.013,0.111,b-a);
    return vec4f(bone,soot,grain,line*(0.391+0.611*uniforms.glaze));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
