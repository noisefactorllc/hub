// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    caustics: f32,
    coral: f32,
    clarity: f32,
    surface: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var rootTex: texture_2d<f32>;

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }

fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }

// A single direction in air defines both Snell's window and the
// underwater beam axis. The horizontal wave train repeats in world space.
fn airSun() -> vec3f { return normalize(vec3f(0.527,0.807,1.0)); }
fn sunlight() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75); }
fn slopeSun() -> vec2f { return sunlight().xz/sunlight().y; }

// A soft colony shadow uses the same upward growth envelope as the tips.
// Store cover and blocker height in coordinates perpendicular to the sun.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = vec2f(pixel.x-101.0,pixel.y-1.0)/20.0;
    var high: f32 = -1.0;
    var sum: f32 = 0.0;
    var cloud: f32 = 0.0;
    var mean: f32 = 0.0;
    for (var i: i32 = 0; i<96; i++) {
        var base: vec4f = textureLoad(rootTex,vec2i(0,i),0);
        var size: f32 = base.w;
        var delta: vec2f = p-base.xz;
        delta.y = wrapMod(delta.y+9.0,18.0)-9.0;
        if (abs(delta.x)>3.3 || abs(delta.y)>4.81) { continue; }
        var gene: vec4f = textureLoad(rootTex,vec2i(1,i),0);
        var h: f32 = base.y+size*0.623;
        var q: vec2f = (delta+slopeSun()*h+vec2f(0.32*size*gene.w,0.0))/size;
        q.y -= 0.24*q.x;
        var r: f32 = length(q*vec2f(1.0,0.88));
        var w: f32 = (1.0-smoothstep(0.39,1.09,r));
        if (w>0.0) {
            var tip: f32 = h+size*(0.31+0.05*sin(8.0*q.x+4.0*q.y))*(1.0-sat(r));
            if (gene.z<0.235) { tip = h+0.041*size; }
            high = max(high,tip);
            cloud = max(cloud,w);
            mean += tip*w;
            sum += w;
        }
    }
    return vec4f(cloud,mean/max(0.0001,sum),high,min(1.0,sum));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
