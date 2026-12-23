// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    tide: f32,
    dusk: f32,
    lanterns: f32,
    mist: f32,
    ripple: f32,
    weathering: f32,
    drift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Each row holds two staggered banks of stones and tide-washed rubble.
// Periodic integer keys keep every boulder in place across the loop.
fn draw(pixel: vec2f) -> vec4f {
    var cell: vec2f = floor(pixel);
    var layer: i32 = i32(pixel.y)%3;
    var j: f32 = cell.x;
    var r: f32 = hashCell(vec2i(cell));
    var v: f32 = hashCell(vec2i(cell+vec2f(71.0,37.0)));
    var w: f32 = hashCell(vec2i(cell+vec2f(117.0,139.0)));
    var x: f32 = 4.291+0.271*(r-0.5);
    var z: f32 = (v-0.5)*0.173;
    var size: f32 = 0.531+0.193*w;
    var flatten: f32 = 0.47+0.231*v;
    if (i32(j)%3==0) { flatten = 0.607+0.091*v; }
    if (layer==1) {
        x = 3.549+0.271*(r-0.5);
        z = 0.371+0.193*(v-0.5);
        size = 0.391+0.247*w;
        if (r<0.159) { size *= 0.39; }
        flatten = 0.391+0.231*r;
    }
    if (layer==2) {
        x = 3.171+0.517*(r-0.5);
        z = (v-0.5)*0.553;
        size = 0.107+0.281*w;
        if (r>0.871) { size *= 0.17; }
        flatten = 0.351+0.239*v;
    }
    if (i32(j+cell.y)%4==1) { flatten += 0.179; }
    return vec4f(x,z,size,flatten);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
