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
    aperture: f32,
    sway: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn orchidView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }

fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(vec2i(vec2f(i.x, y0))), hashCell(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hashCell(vec2i(vec2f(i.x, y1))), hashCell(vec2i(vec2f(i.x + 1.0, y1))), u.x),
        u.y
    );
}

// Swell entering the reef steepens at the shoal. Store both surfaces for the same ray.
fn draw(pixel: vec2f) -> vec4f {
    var xz: vec2f = (pixel-vec2f(0.5))/12.0-vec2f(18.0,0.0);
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var s: f32 = xz.y*0.130899694;
    var n: f32 = noise2Z(xz*vec2f(0.891,0.75),36.0)-0.5;
    var grit: f32 = noise2Z(xz*vec2f(2.41,2.0),96.0)-0.5;
    var low: f32 = noise2Z(xz*vec2f(0.311,0.375),18.0)-0.5;
    var mask: f32 = xz.x+1.317+0.117*(xz.y-48.0*orchidView()*smoothstep(19.0,35.0,xz.y))+1.611*low;
    var shoal: f32 = smoothstep(0.11,3.713,mask);
    var sand: f32 = -0.011-0.069*shoal+0.057*n+0.019*grit+0.074*low;
    var wave: f32 = 27.0*s+0.553*xz.x+5.0*t+0.33*n+0.716*sin(3.0*s+t+0.73*xz.x);
    var second: f32 = 13.0*s+0.797*xz.x+3.0*t+1.359*low;
    var cap: f32 = 0.5+0.5*sin(wave+0.473*sin(wave));
    var tide: f32 = 0.019+0.016*cos(t)+0.021*shoal*(0.439*sin(second)+2.237*sq(sq(cap)));
    tide += 0.0053*sin(44.0*s-1.71*xz.x+7.0*t+0.83*n);
    tide += 0.005*grit+0.006*n+0.0091*low;
    return vec4f(tide,sand,0.0,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
