// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    steam: f32,
    minerals: f32,
    turquoise: f32,
    sunlight: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var basinTex: texture_2d<f32>;

const TAU: f32 = 6.28318530718;
const PERIOD_Z: f32 = 24.0;
const TIER_SCALE: f32 = 3.08;
fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn hash21(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hash21(vec2i(i)),hash21(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hash21(vec2i(i+vec2f(0.0,1.0))),hash21(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn sat(x: f32) -> f32 { return clamp(x,0.0,1.0); }
fn sq(x: f32) -> f32 { return x*x; }
fn bell(x: f32) -> f32 { return exp(-x*x); }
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

fn fbm4(p: vec2f) -> f32 {
    var s: f32 = 0.0;
    var a: f32 = 0.5;
    var q: vec2f = p;
    for (var i: i32 = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2f(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2f(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

fn eddy(p: vec3f, rep: f32) -> f32 {
    var b: vec3f = floor(p);
    var f: vec3f = fract(p);
    f = f*f*(vec3f(3.0)-2.0*f);
    var uv: vec2f = b.xy+vec2f(39.0,91.0)*wrapMod(b.z,rep);
    var a: f32 = mix(hash21(vec2i(uv)),hash21(vec2i(uv+vec2f(1.0,0.0))),f.x);
    var c: f32 = mix(hash21(vec2i(uv+vec2f(0.0,1.0))),hash21(vec2i(uv+vec2f(1.0))),f.x);
    uv = b.xy+vec2f(39.0,91.0)*wrapMod(b.z+1.0,rep);
    var d: f32 = mix(hash21(vec2i(uv)),hash21(vec2i(uv+vec2f(1.0,0.0))),f.x);
    var e: f32 = mix(hash21(vec2i(uv+vec2f(0.0,1.0))),hash21(vec2i(uv+vec2f(1.0))),f.x);
    return mix(mix(a,c,f.y),mix(d,e,f.y),f.z);
}

// Adjacent slices share a texel pair, including the end of the flight.
fn mist(xy: vec2f, z: f32, t: f32) -> vec2f {
    var x: f32 = xy.x;
    var y: f32 = xy.y;
    var st: vec3f = vec3f(0.71*x,1.04*y,z*0.75);
    var driftUV: vec3f = vec3f(0.33*sin(t),0.513*cos(t),0.131*cos(2.0*t));
    var twist: f32 = eddy(st+driftUV,18.0);
    var fold: f32 = eddy(st*2.0+vec3f(1.29*twist)-driftUV,36.0);
    var burn: f32 = 0.73*twist+0.36*fold;
    var rho: f32 = 0.0;
    var band: f32 = floor(z/3.0);
    for (var i: i32 = -1; i <= 1; i++) {
        var k: f32 = band+f32(i);
        var id: f32 = wrapMod(k,8.0);
        var seed: f32 = hash21(vec2i(vec2f(id,17.0)));
        var origin: f32 = -6.61+13.74*seed;
        if (id == 1.0) { origin = 2.29; }
        if (id == 2.0) { origin = -3.29; }
        if (id == 3.0) { origin = -5.31; }
        if (id == 4.0) { origin = 1.29; }
        if (id == 5.0) { origin = 6.81; }
        var dz: f32 = z-3.0*(k+0.5);
        // Anchor to the same submerged ledge or pool that the camera sees.
        var cell: vec2i = vec2i(i32(480.5+(origin-0.5*(min(origin+5.625,0.0)+max(origin-5.625,0.0)))*(1024.0/24.0)),i32((id+0.5)*128.0));
        var bed: vec2f = textureLoad(basinTex,cell,0).xy;
        var base: f32 = max(bed.x,bed.y)-0.076;
        var rise: f32 = y-base+0.55*(twist-0.5);
        var spread: f32 = 0.371+0.24*max(0.0,rise);
        var u: f32 = x-origin-0.17*rise+2.83*(burn-0.514)+0.29*sin(t+rise+id);
        var taper: f32 = 1.0-smoothstep(0.724,2.76+1.16*seed,rise+1.16*(fold-0.47));
        var plume: f32 = exp(-sq(u/spread)-sq((dz+0.91*(twist-0.5))/(0.72*spread+0.42)));
        rho += plume*taper*smoothstep(-0.28,0.24,rise);
    }
    var fine: f32 = eddy(st*4.0+vec3f(1.63*twist)+driftUV,72.0);
    rho *= smoothstep(0.427,0.761,burn*0.72+0.29*fine);
    rho += 0.017*bell(1.91*(y-1.24))*fold;
    rho *= 1.0-smoothstep(9.1,12.61,abs(x));
    var illum: f32 = sat(0.31+0.51*fine+0.46*twist-0.39*rho);
    return vec2f(rho,illum*rho);
}
fn draw(px: vec2f) -> vec4f {
    var tile: vec2f = floor(px/vec2f(128.0,48.0));
    var q: vec2f = px-tile*vec2f(128.0,48.0)-vec2f(0.5);
    var z: f32 = (tile.x+tile.y*8.0)*0.375;
    var xy: vec2f = vec2f((q.x-64.0)*0.2,q.y*0.135);
    var t: f32 = TAU*fract(uniforms.time);
    return vec4f(mist(xy,z,t),mist(xy,wrapMod(z+0.375,24.0),t));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
