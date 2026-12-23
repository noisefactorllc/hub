// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    rapids: f32,
    maple: f32,
    mist: f32,
    sunbeams: f32,
    leaves: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var clastTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 36.0;

fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return f32(h^(h>>16u))*2.32830643654e-10;
}
fn gorgeX(z: f32) -> f32 {
    var a: f32 = z*TAU/PERIOD_Z;
    return 0.71*sin(a)-0.36*cos(2.0*a+0.35)+0.13*cos(4.0*a);
}

fn mappedNoise(p: vec2f, period: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var y0: f32 = wrapMod(i.y,period);
    var y1: f32 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(vec2i(floor((vec2f(i.x,y0))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))),hash21(vec2i(floor((vec2f(i.x+1.0,y0))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))),u.x),
               mix(hash21(vec2i(floor((vec2f(i.x,y1))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))),hash21(vec2i(floor((vec2f(i.x+1.0,y1))*vec2f(71.0,83.0)+vec2f(4.0,3.0)))),u.x),u.y);
}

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
        // Intersect a compressed ellipsoid with tilted joint planes.
        // Opposing facets flatten the crown, with a rounded water-worn toe.
        var r: vec2f = vec2f(dot(u,axis),dot(u,vec2f(-axis.y,axis.x)))/vec2f(0.719,0.491+0.103*b);
        var t: vec2f = abs(r);
        var octagon: f32 = max(max(t.x,t.y),0.57*t.x+0.773*t.y);
        if (octagon>=1.0) { continue; }
        var c: f32 = (inverseSqrt(dot(axis,axis))-0.44)/0.64;
        var upper: f32 = 0.63+0.263*a+(0.19-0.36*b)*r.x+(0.25*a-0.11)*r.y;
        upper = min(upper,0.941-0.361*r.x-0.341*r.y);
        upper = min(upper,1.067+0.497*r.x+0.247*r.y);
        var bevel: f32 = 1.04-0.343*octagon-1.871*max(0.0,octagon-0.587);
        var dome: f32 = sqrt(max(0.0,1.0-dot(r,r)*0.85));
        var clast: f32 = min(bevel,mix(upper,dome,abrasion));
        var h: f32 = max(0.0,clast-0.079)*size*(0.232+0.322*c);
        if (h>best.x) { best = vec2f(h,c); }
    }
    return best;
}

// Use signed elevation for the two faces of the gorge. Intersecting
// these faces with the bed gives recessed walls below projecting strata.
fn draw(pixel: vec2f) -> vec4f {
    var u: vec2f = (pixel-vec2f(224.0,0.0))*vec2f(0.0375,0.045);
    var y: f32 = abs(u.x);
    var s: f32 = sign(u.x);
    var a: f32 = u.y*TAU/36.0;
    var shoulder: f32 = mappedNoise(u*vec2f(0.38,0.25),9.0);
    var grit: f32 = mappedNoise(u*vec2f(7.2,6.5),234.0);
    var p: vec2f = vec2f(u.x+0.45*sin(2.0*a)+0.213*cos(4.0*a+u.x),u.y+0.34*u.x);
    var joint: f32 = mappedNoise(p*vec2f(2.04,1.25),45.0);
    var cleavage: f32 = abs(2.0*joint-1.0);
    var cut: f32 = 1.0-smoothstep(0.02,0.177,cleavage);
    var ledge: vec2f = rockShelf(p*vec2f(1.53,1.0),13.0,0,0.04);
    var cap: vec2f = rockShelf(p,31.0,13,0.12);
    var jut: f32 = max(0.85*ledge.x,0.81*cap.x+0.18*ledge.x);
    var width: f32 = 3.94+0.21*s*sin(a*2.0+0.36)+0.93*(shoulder-0.5)+0.26*y;
    width += smoothstep(2.13,6.19,y)*(0.41+1.91*shoulder);
    width -= jut*(0.67+0.37*joint)+0.19*grit-0.094*cut;
    width = mix(5.43,width,smoothstep(0.02,1.47,y));
    var tuft: f32 = smoothstep(0.35,0.78,0.56*shoulder+0.34*joint+0.21*grit);
    return vec4f(gorgeX(u.y)+s*width,ledge.y,tuft,jut);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
