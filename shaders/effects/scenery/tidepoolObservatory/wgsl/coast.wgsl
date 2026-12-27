// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    revolve: f32,
    tide: f32,
    basalt: f32,
    rain: f32,
    patina: f32,
    ember: f32,
    storm: f32,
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

fn bell(x: f32) -> f32 { return exp(-x*x); }

// A cliff profile varies with azimuth alone. Keep its height and strata
// at the probe's own angular pitch for all elevations.
fn draw(pixel: vec2f) -> vec4f {
    var signedX: f32 = pixel.x-544.0;
    var xPixel: f32 = abs(signedX);
    var w: f32 = (xPixel+3.25*max(0.0,xPixel-416.0))/960.0;
    w *= 2.0*step(0.0,signedX)-1.0;
    var angle: f32 = w*(1.217+1.92459265*abs(w));
    var dir: vec2f = vec2f(sin(angle),cos(angle));
    var x: f32 = mix(angle,sin(angle),smoothstep(1.31,2.711,abs(angle)));
    var k: i32 = i32(pixel.y);
    var layer: f32 = f32(k);
    var ridge: f32 = fbm(dir*vec2f(9.71,5.171)+vec2f(9.171*layer));
    var rise: f32 = smoothstep(-0.451+0.089*layer,0.119+0.137*layer,x);
    var scree: f32 = fbm(dir*91.71+vec2f(1.19*ridge+0.79*layer));
    var h: f32 = 0.037+0.061*(ridge-0.371)-0.029*layer+0.191*rise+0.041*(scree-0.5);
    h *= smoothstep(-0.461+0.131*layer,-0.331+0.213*layer,x);
    if (k==0) {
        h += 0.033*bell((x+0.467)*97.0)+0.033*bell((x+0.371)*29.1);
        h += 0.011*(scree-0.451);
    }
    return vec4f(h,ridge,scree,0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
