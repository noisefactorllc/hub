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

// A periodic survey shared by the camera, rapids and contact shadows.
// Conjugate fractures cut both the river stones and the upper shelves.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = pixel*vec2f(0.03125,0.045)-vec2f(7.0,0.0);
    var x: f32 = abs(p.x-gorgeX(p.y));
    var a: f32 = p.y*(TAU/PERIOD_Z);
    var mass: f32 = mappedNoise(vec2f(p.x*0.62,p.y*0.25),9.0);
    var scree: f32 = mappedNoise(p*vec2f(1.79,1.5),54.0);
    var grit: f32 = mappedNoise(p*vec2f(7.3,7.0),252.0);
    var bank: f32 = x-2.91+0.27*sin(3.0*a+0.9*p.x)+1.1*(mass-0.50)+0.37*(scree-0.5);
    var ridge: f32 = smoothstep(-1.04,0.87,bank);
    var wall: f32 = smoothstep(0.19,2.17,bank);
    var crest: f32 = smoothstep(-0.48,0.18,cos(6.0*a+0.82*sin(2.0*a)+0.54*p.x));
    var bed: f32 = -0.543+0.084*grit+0.141*scree+0.066*crest;
    bed += 0.45*ridge+wall*(0.43+0.58*mass+0.33*scree);
    var granite: vec2f = rockShelf(p,13.0,0,0.045);
    var block: vec2f = rockShelf(p+vec2f(3.28,1.63),31.0,13,0.125);
    var gravel: vec2f = rockShelf(p,85.0,44,0.55);
    var cut: f32 = abs(2.0*mappedNoise(vec2f(p.x*1.98+0.17*scree,p.y*2.25),81.0)-1.0);
    var vein: f32 = 1.0-smoothstep(0.003,0.153,cut);
    var slab: f32 = granite.x*(0.517+0.079*crest+0.58*ridge+0.23*wall);
    var cobble: f32 = block.x*(0.48+0.19*crest+0.93*ridge);
    var rise: f32 = max(max(slab,cobble+0.15*slab),gravel.x);
    rise *= (0.91+0.16*scree+0.092*grit-0.091*vein);
    var moss: f32 = smoothstep(0.36,0.77,mass*0.51+0.42*scree+0.26*grit)*ridge;
    // Gravel bars pin a pair of exposed slabs across the stream.
    var bar: f32 = wrapMod(p.y-0.84,9.0)-4.5;
    var stagger: f32 = 0.48*sin(4.0*a);
    var d0: vec2f = vec2f((p.x-gorgeX(p.y)+1.43+stagger)*1.12,(bar-0.6)*1.65);
    var d1: vec2f = vec2f((p.x-gorgeX(p.y)-1.18+stagger)*1.28,(bar+0.13)*1.51);
    var radial: f32 = min(dot(d0,d0),dot(d1,d1));
    var roof: f32 = min(0.94+0.37*bar-0.13*p.x,0.91-0.37*bar+0.13*p.x);
    var shelf: f32 = min(sqrt(max(0.0,1.17-radial+0.24*scree)),roof);
    rise = max(rise,(0.74+0.16*scree)*(shelf-0.087*vein+0.098*(grit-0.51)));
    rise += 0.105*exp(-bar*bar*1.25);
    var h: f32 = bed+rise+ridge*(0.084*grit+0.164*moss-0.097*vein);
    var seam: f32 = smoothstep(0.04,0.24,h);
    h += seam*(0.042*(grit-0.6)-0.051*vein);
    var tone: f32 = mix(gravel.y,block.y,step(gravel.x,cobble));
    if (radial<1.0) { tone = 0.31+0.43*mass; }
    return vec4f(h,mix(tone,granite.y,step(cobble,slab)),moss,rise);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
