// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    neon: f32,
    windows: f32,
    vapor: f32,
    traffic: f32,
    rain: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Rows of tenements descend toward the highway. Leave its serpentine
// easement open between the inner faces of the towers.
fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.y);
    var f: f32 = f32(i);
    var a: f32 = hashCell(vec2i(vec2f(f,27.0)));
    var b: f32 = hashCell(vec2i(vec2f(f,91.0)));
    var c: f32 = hashCell(vec2i(vec2f(f,11.0)));
    var j: f32 = f32(i/2);
    var s: f32 = 4.0*fract(0.5*f)-1.0;
    var layer: i32 = i/48;
    var k: f32 = f32(layer);
    var row: f32 = j-k*24.0;
    var z: f32 = 39.0+22.0*row+10.0*k+6.0*(a-0.5);
    var w: f32 = 6.7+5.67*b;
    var d: f32 = 6.91+4.79*c;
    var h: f32 = (0.86*b-0.611)*min(z,141.0);
    var x: f32 = s*(11.6+w+0.088*z+6.3*c+k*28.0)+0.049*z;
    if (layer > 0) { h += 13.19*k; }
    if (layer == 3) {
        x = (j-83.37)*22.2+9.21*(a-0.5);
        z = 599.0+52.0*b;
        h = -71.0+181.0*c;
    }
    // Smaller buildings step down into the gorge below the expressway.
    if (i >= 144 && i < 170) {
        z = 51.0+15.4*(j-72.0)+8.0*a;
        d = 3.47+3.18*a;
        w = 2.67+4.31*b;
        x = s*(w+6.5+0.019*z+7.1*c);
        if (s > 0.0) { x += 0.219*z; }
        h = -25.81+23.1*c+3.31*sin(2.37*f);
        if (i == 149 || i == 157 || i == 154 || i == 162) { h += 19.1; }
    }
    if (i >= 170) {
        x = (f-180.3)*18.61+11.5*a;
    }
    if (i == 168) { x = -9.1; z = 179.0; w = 4.63; h = -4.17; }
    if (i == 0) { x = -21.67; z = 28.0; w = 10.61; d = 9.72; h = 28.17; }
    if (i == 1) { x = 27.81; z = 33.51; w = 8.68; d = 10.91; h = 31.4; }
    if (i == 2) { x = -31.42; z = 55.0; w = 9.97; d = 8.53; h = 9.92; }
    if (i == 3) { x = 29.71; z = 53.41; w = 6.13; d = 6.19; h = -15.5; }
    if (i == 4) { x = -18.01; z = 65.2; w = 6.24; d = 6.6; h = -20.64; }
    if (i == 5) { x = 34.19; z = 82.41; w = 7.31; d = 8.19; h = -16.311; }
    if (i == 6) { x = -23.56; z = 135.8; w = 8.31; d = 11.181; h = 22.36; }
    if (i == 7) { x = 51.71; z = 114.14; w = 11.74; d = 12.33; h = 15.987; }
    if (i == 8) { x = 28.7; z = 418.0; w = 6.72; d = 9.4; h = 91.31; }
    if (i == 9) { x = 49.0; z = 337.0; w = 8.75; d = 8.19; h = 25.19; }
    if (i == 10) { x = 8.1; z = 266.0; w = 6.71; d = 7.19; h = 23.19; }
    if (pixel.x < 1.0) { return vec4f(x,z,w,d); }
    return vec4f(h,a,b,c);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
