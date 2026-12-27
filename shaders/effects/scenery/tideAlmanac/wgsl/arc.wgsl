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
    heave: f32,
    wash: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }

fn bell(a: f32) -> f32 { return exp(-a*a); }

// A strand is a short burst from an impact. Each bead has its own
// launch time and velocity. The flight returns below the moving sea.
fn draw(pixel: vec2f) -> vec4f {
    var j: f32 = floor(pixel.y);
    var key: vec2f = vec2f(j,77.0);
    var c: f32 = hashCell(vec2i(key+vec2f(13.0,53.0)));
    var seed: f32 = hashCell(vec2i(floor(pixel)));
    var burst: f32 = 3.0*fract(uniforms.time)+0.137;
    var offset: f32 = 0.137*(c-0.47);
    var impact: vec3f = vec3f(0.231,0.429,5.713);
    var strength: f32 = 1.0;
    if (j>=51.0) {
        impact = vec3f(-1.319,0.431,6.91);
        offset -= 0.183;
        strength = 0.741;
    }
    if (j>=67.0) {
        impact = vec3f(1.191,0.263,5.331);
        offset += 0.197;
        strength = 0.641;
    }
    var start: f32 = 0.063*(pixel.x/32.0-0.5)+0.031*seed;
    var flight: f32 = burst-offset-start+0.049;
    var age: f32 = fract(flight)*1.79;
    var eventNo: f32 = floor(flight)-3.0*floor(flight/3.0);
    var id: vec2f = key+vec2f(0.0,319.0*eventNo);
    var a: f32 = hashCell(vec2i(id));
    var b: f32 = hashCell(vec2i(id+vec2f(7.0,19.0)));
    var theta: f32 = 6.2831853*a+0.739*(hashCell(vec2i(floor(pixel)+vec2f(17.3)))-0.5);
    var speed: f32 = (0.783+0.269*uniforms.wash)*strength;
    var lift: f32 = speed*(4.13+4.419*b+(0.711+1.37*age)*(seed-0.5));
    var outward: vec2f = vec2f(cos(theta),sin(theta));
    var origin: vec2f = outward*(0.091+0.291*c);
    var velocity: vec2f = outward*(0.757+2.271*(1.0-b*b))*speed;
    var horizontal: vec2f = origin+velocity*age;
    var spread: f32 = age*(0.139+0.891*age+0.319*seed);
    horizontal += spread*vec2f(seed-0.69,hashCell(vec2i(floor(pixel)+vec2f(71.0)))-0.5);
    var y: f32 = age*(lift-9.41*age)+0.39*spread*(seed-0.5);
    var size: f32 = hashCell(vec2i(floor(pixel)+vec2f(0.0,49.0)));
    var radius: f32 = (0.0021+0.0103*size*sq(size)+0.0059*bell((age-0.139)*9.31))*speed;
    radius *= smoothstep(0.0,0.117,age)*smoothstep(-0.31,0.191,y);
    if (seed<0.317) { radius = 0.0; }
    return vec4f(impact+vec3f(horizontal.x,y,horizontal.y),radius);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
