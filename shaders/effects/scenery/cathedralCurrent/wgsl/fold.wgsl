// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    pulse: f32,
    tide: f32,
    radiance: f32,
    sunlight: f32,
    coral: f32,
    particles: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u))*2.32830643654e-10;
}

fn spin(p: vec2f, a: f32) -> vec2f {
    return vec2f(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}


fn square(a: f32) -> f32 {
    return a*a;
}

fn centered(pixel: vec2f) -> vec2f {
    return (pixel-0.5*uniforms.resolution)/uniforms.resolution.y*max(1.0,1.16*uniforms.resolution.y/uniforms.resolution.x);
}

fn eyeShift() -> vec2f {
    return vec2f(1.65*(uniforms.travel-0.5),0.58*(uniforms.altitude-0.5));
}

// Store cross-sections of each folded arm in the frame of the bell.
// A compressed side branches into a shorter secondary frill.
fn draw(pixel: vec2f) -> vec4f {
    var col: i32 = i32(pixel.x);
    var k: f32 = f32(col / 3);
    var side: f32 = f32(col % 3) - 1.0;
    var t: f32 = 6.28318530718 * fract(uniforms.time);
    var y: f32 = (floor(pixel.y) - 3.0) * 0.054;
    var a: f32 = 2.39996323 * k;
    var phase: f32 = a - 0.41 * cos(t) + 0.43 * uniforms.tide + 0.811 * sin(2.331 * y - 2.0 * t + 0.571 * a);
    var span: f32 = 1.98 + 0.58 * cos(a);
    var flare: f32 = smoothstep(-0.14, 0.36, y);
    var taper: f32 = 1.0 - smoothstep(0.62 * span, span, y);
    var dist: f32 = (0.075 + 0.325 * flare) * (1.20 - 0.22 * uniforms.pulse);
    var bend: f32 = 0.21 * sin(3.113 * y - 2.0 * t + 0.371 * a) + 0.105 * cos(5.17 * y - t + a);
    var core: vec2f = vec2f(sin(phase), cos(phase)) * dist;
    core += vec2f(bend, -bend * 0.311) * flare;
    var g: f32 = 19.9 * y + 2.81 * sin(6.271 * y + a) + 3.0 * t;
    var fold: f32 = sin(g) + 0.37 * sin(3.0 * g + 5.0 * a);
    var ang: f32 = a + 7.19 * y + 1.71 * fold + t;
    var normal: vec2f = vec2f(cos(ang), sin(ang));
    var rib: f32 = 0.34 + 0.66 * taper;
    var shift: f32 = (0.175 + 0.052 * fold) * side;
    var seed: f32 = hashCell(vec2i(floor(pixel)));
    core += normal * ((0.064 * fold + 0.036 * (seed - 0.5) + shift) * rib);
    var radius: f32 = (0.058 + 0.021 * seed + 0.011 * sin(2.0 * g)) * taper;
    radius *= (1.0 - 0.34 * abs(side)) * smoothstep(-0.171, -0.051, y);
    return vec4f(core.x, y + 0.016 * sin(3.0 * g + side), core.y, radius);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
