// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    icebergs: f32,
    glacierBlue: f32,
    ripples: f32,
    twilight: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }

fn shore(x: f32) -> f32 {
    var t: f32 = x*0.2617993878;
    return 2.411+0.191*sin(t)+0.139*sin(3.0*t+0.36)+0.085*sin(8.0*t+2.17);
}
fn sandLevel(p: vec2f) -> f32 {
    var dist: f32 = shore(p.x)-p.y;
    return 0.091*dist+0.007*sin(3.14159265*p.x+3.77*p.y)+0.009*cos(5.7595865*p.x-2.71*p.y);
}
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

// A patch of cobbles stores upper envelopes, not just color. Sample across
// cell boundaries and wrap the stone identity at the end of the track.
fn pebble(p: vec2f, count: f32) -> vec3f {
    var u: vec2f = p*(count/24.0);
    var h: f32 = 0.0;
    var tone: f32 = 0.0;
    var slope: f32 = 0.0;
    // Every radius is below half a cell. Only the four cells
    // meeting at the nearest lattice vertex can cover this point.
    var low: vec2f = floor(u-vec2f(0.5));
    for (var k: i32 = 0; k<4; k++) {
        var cell: vec2f = low+vec2f(f32(k%2),f32(k/2));
        var id: vec2f = vec2f(wrapMod(cell.x,count),cell.y);
        var s: f32 = hashCell(vec2i(id));
        var center: vec2f = vec2f(hashCell(vec2i(id+vec2f(78.0))),hashCell(vec2i(id+vec2f(19.0))));
        var delta: vec2f = turn(u-cell-center,6.28*s);
        var width: f32 = 0.117+0.321*hashCell(vec2i(id+vec2f(96.0)));
        var q: vec2f = delta*vec2f(1.0,1.0+0.84*s);
        var rock: f32 = sqrt(max(0.0,width*width-dot(q,q)));
        var high: f32 = rock*(0.73+0.31*s)-0.179*width;
        if (high>h) {
            h = high;
            tone = s;
            slope = rock/width;
        }
    }
    return vec3f(24.0*h/count,tone,slope);
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(0.0,32.0))/64.0;
    var d: f32 = shore(p.x)-p.y;
    var grit: f32 = noise2Z(p.yx*37.0,888.0);
    var boulder: vec3f = pebble(p,107.0);
    var scree: vec3f = pebble(p,272.0);
    var cover: f32 = smoothstep(0.347,0.709,fbm3Z(p.yx*1.25,30.0)+0.059*d);
    var island: f32 = smoothstep(0.31,0.82,cover+0.42*(boulder.y-0.16));
    boulder.x *= island*(0.51+0.639*smoothstep(0.11,0.782,d));
    boulder.z *= island;
    scree.x *= 0.124+0.641*cover;
    scree.z *= cover;
    var stone: vec3f = boulder;
    if (scree.x>boulder.x) { stone = scree; }
    var level: f32 = sandLevel(p)+(0.0027+0.0015*uniforms.ripples)*(grit-0.5);
    return vec4f(level+stone.x,stone.y,stone.z,grit);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
