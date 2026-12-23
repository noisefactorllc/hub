// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    alpenglow: f32,
    snow: f32,
    clarity: f32,
    ripples: f32,
    mist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var clastTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

#include "shared/sceneryHash.wgsl"

fn tarnCenterX(z: f32) -> f32 {
    var a: f32 = z*(TAU/PERIOD_Z);
    return 0.62*sin(a)-0.28*cos(2.0*a+0.7);
}

// Periodic survey of the moraine. Each raised stone has several independent
// fracture planes and a rounded toe buried in the sediment.

fn rockShelf(xz: vec2f, repeatZ: f32, row: i32, abrasion: f32) -> vec2f {
    var size: f32 = PERIOD_Z/repeatZ;
    var q: vec2f = vec2f(xz.x*0.78,xz.y)/size;
    var base: vec2f = floor(q);
    var best: vec2f = vec2f(0.0);
    for (var i: i32 = 0; i < 9; i++) {
        var g: vec2f = base+vec2f(f32(i%3),f32(i/3))-vec2f(1.0);
        var seed: vec4f = textureLoad(clastTex,vec2i(i32(g.x)+48,i32(wrapMod(g.y,repeatZ))+row),0);
        var u: vec2f = q-g-vec2f(0.13)-seed.xy*0.74;
        var a: f32 = seed.x;
        var b: f32 = seed.y;
        var axis: vec2f = seed.zw;
        var r: vec2f = vec2f(dot(u,axis),dot(u,vec2f(-axis.y,axis.x)))/vec2f(0.68,0.36+0.16*b);
        var radius2: f32 = dot(r,r);
        if (radius2>=1.0) { continue; }
        var c: f32 = (inverseSqrt(dot(axis,axis))-0.44)/0.64;
        var upper: f32 = min(0.68+0.28*a+0.27*r.x-0.32*r.y,0.82-0.37*r.x-0.21*r.y);
        upper = min(upper,1.06+0.90*r.y-0.15*r.x);
        var dome: f32 = sqrt(1.0-radius2);
        var clast: f32 = mix(min(dome*1.08,upper),dome,abrasion);
        var h: f32 = max(0.0,clast-0.18)*size*(0.22+0.39*c);
        if (h>best.x) { best = vec2f(h,c); }
    }
    return best;
}

fn draw(pixel: vec2f) -> vec4f {
    var xz: vec2f = pixel*vec2f(0.045,0.0375)-vec2f(14.4,0.0);
    var a: f32 = xz.y*TAU/PERIOD_Z;
    var x: f32 = xz.x-tarnCenterX(xz.y);
    var inlet: f32 = 4.32+1.10*sin(a+0.8)+0.39*sin(3.0*a-1.50);
    if (x>0.0) { inlet = 4.73+1.32*cos(a-0.5)+0.45*sin(2.0*a-0.58); }
    var fans: f32 = nm_scenery_mapped_noise(xz*vec2f(0.37,0.25),6.0);
    var shale: f32 = nm_scenery_mapped_noise(xz*vec2f(1.12,0.75),18.0);
    var sand: f32 = nm_scenery_mapped_noise(xz*vec2f(5.83,6.0),144.0);
    var beach: f32 = abs(x)-inlet+0.78*(fans-0.50)+0.42*(shale-0.42);
    var floorY: f32 = -0.49+0.13*fans+0.08*shale+0.039*sand+0.37*smoothstep(-3.90,0.8,beach);
    var cliff: f32 = smoothstep(1.0,9.6,beach);
    floorY += cliff*(0.54+3.14*fans+0.59*shale);
    var granite: vec2f = rockShelf(xz,13.0,0,0.10);
    var stones: vec2f = rockShelf(xz,31.0,13,0.37);
    var gravel: vec2f = rockShelf(xz,85.0,44,0.64);
    var shelf: f32 = smoothstep(-1.64,0.75,beach+0.65*(fans-0.5));
    var bed: f32 = floorY+0.148*shelf;
    var slab: f32 = granite.x*shelf*(0.72+0.38*shale);
    var drumlin: f32 = stones.x*smoothstep(-2.9,0.9,beach+0.95*shale);
    var grit: f32 = gravel.x*(1.0-0.66*shelf);
    var seam: f32 = abs(2.0*nm_scenery_mapped_noise(vec2f(2.51*xz.x+shale*0.23,1.875*xz.y),45.0)-1.0);
    var split: f32 = (1.0-smoothstep(0.011,0.11,seam))*0.12;
    var fracture: f32 = (shale-0.47)*0.22+0.085*(sand-0.5)-split;
    var h: f32 = bed+max(grit,max(slab*(1.0+fracture),drumlin+0.18*slab));
    h += smoothstep(0.01,0.16,h-bed)*(0.035*(sand-0.40)-0.18*split);
    var tuft: f32 = smoothstep(0.52,0.79,shale+0.13*sand)*smoothstep(0.035,0.15,h);
    h += tuft*(0.012+0.069*sand+0.045*seam);
    var tone: f32 = mix(gravel.y,stones.y,step(grit,drumlin));
    tone = mix(tone,granite.y,step(max(grit,drumlin),slab));
    return vec4f(h,tone,shale,h-bed);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
