// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    sunbeams: f32,
    mist: f32,
    foliage: f32,
    water: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;

fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }

fn wrapMod(x: f32, m: f32) -> f32 { return x - m * floor(x / m); }

fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2Z(p: vec2f, repY: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var u: vec2f = f * f * (vec2f(3.0) - 2.0 * f);
    var y0: f32 = wrapMod(i.y, repY);
    var y1: f32 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(vec2i(vec2f(i.x, y0))), hash21(vec2i(vec2f(i.x + 1.0, y0))), u.x),
        mix(hash21(vec2i(vec2f(i.x, y1))), hash21(vec2i(vec2f(i.x + 1.0, y1))), u.x),
        u.y
    );
}

fn fbm3Z(p: vec2f, repY: f32) -> f32 {
    var v: f32 = 0.0;
    var a: f32 = 0.52;
    var q: vec2f = p;
    var r: f32 = repY;
    for (var i: i32 = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2f(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

// Gently meandering coastal redwood ravine creek centerline.
fn creekCenterX(pzLin: f32) -> f32 {
    var a: f32 = pzLin * (TAU / PERIOD_Z);
    return 0.72 * sin(a) - 0.28 * cos(2.0 * a + 0.6);
}

// Search neighbouring cells so leaning shoulders continue across the lattice.
fn outcrop(p: vec2f, rows: f32, grit: f32) -> vec2f {
    var pitch: f32 = PERIOD_Z/rows;
    var g: vec2f = p/pitch;
    var best: vec2f = vec2f(-2.0,0.0);
    for (var j: i32 = -1; j<=1; j++) {
        for (var i: i32 = -1; i<=1; i++) {
            var id: vec2f = floor(g)+vec2f(f32(i),f32(j));
            var key: vec2f = vec2f(id.x+rows,wrapMod(id.y,rows));
            var a: f32 = hash21(vec2i(key));
            var b: f32 = hash21(vec2i(key+vec2f(31.0,172.0)));
            var c: f32 = hash21(vec2i(key+vec2f(-128.0,49.0)));
            var d: vec2f = g-id-vec2f(0.18)-0.64*vec2f(b,c);
            d.x += (a-0.5)*d.y;
            var q: vec2f = d/vec2f(0.23+a*0.34,0.30+b*0.38);
            var r: f32 = dot(q,q);
            var cap: f32 = min(1.0-r,max(0.0,0.72-abs(0.32+q.x)*0.56-q.y*0.19));
            var hh: f32 = (cap*(0.40+0.47*a)-0.13+grit*0.18)*pitch;
            if (r<1.0 && hh>best.x) { best = vec2f(hh,c); }
        }
    }
    return best;
}

// Bed, moving free surface, clast tint and exposed relief.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(256.0,0.0))/32.0;
    var t: f32 = fract(uniforms.time)*TAU;
    var fine: f32 = fbm3Z(p*6.5,156.0)-0.42;
    var clump: f32 = fbm3Z(p*1.25,30.0)-0.44;
    var coarse: f32 = noise2Z(p*0.5,12.0)-0.5;
    var x: f32 = abs(p.x-creekCenterX(p.y))+coarse*0.86+clump*0.36;
    var bank: f32 = smoothstep(1.94,6.37,x);
    var h: f32 = -0.185+smoothstep(0.51,2.11,x)*0.248+bank*2.12+smoothstep(5.1,8.0,x)*2.77;
    h += (0.075+0.31*bank)*fine+(0.12+0.79*bank)*clump+bank*coarse*0.85;
    var pebbles: vec2f = outcrop(p,152.0,fine);
    var slabs: vec2f = outcrop(p,49.0,fine);
    var blocks: vec2f = outcrop(p,17.0,clump+fine*0.45);
    var grit: f32 = max(0.0,pebbles.x);
    var stone: f32 = slabs.x*(0.44+0.41*smoothstep(0.2,1.8,x));
    var chunk: f32 = blocks.x*smoothstep(1.03,2.31,x)-0.20+fine*0.075;
    var dh: f32 = max(grit,max(stone,chunk));
    var tint: f32 = mix(pebbles.y,slabs.y,step(grit,stone));
    tint = mix(tint,blocks.y,step(max(grit,stone),chunk));
    var riffle: f32 = sin(13.0*TAU*p.y/PERIOD_Z+3.0*t+p.x*3.5+clump*2.6);
    var rip: f32 = noise2Z(vec2f(p.x*5.5,p.y*7.0+1.3*sin(t)),168.0)-0.5;
    var chop: f32 = sin(48.0*TAU*p.y/PERIOD_Z+6.0*t+fine*1.9-6.8*p.x);
    var level: f32 = (0.0036*riffle+0.0058*rip+0.00165*chop)*(0.48+0.82*sat(uniforms.water));
    return vec4f(h+dh,level,tint,dh);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
