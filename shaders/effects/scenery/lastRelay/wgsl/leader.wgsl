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
    scan: f32,
    ion: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn noise2(p: vec2f) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    f = f*f*(vec2f(3.0)-2.0*f);
    return mix(mix(hashCell(vec2i(i)),hashCell(vec2i(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(vec2i(i+vec2f(0.0,1.0))),hashCell(vec2i(i+vec2f(1.0))),f.x),f.y);
}

fn fbm4(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 4; i++) {
        v += a*noise2(p);
        p = vec2f(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2f(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

fn loopTime() -> f32 { return 6.28318530718*fract(uniforms.time); }

// A leader is parameterized along its chord. Displace only across
// that chord so that the channel remains single-valued in its own frame.
fn flashPath(a: vec2f, b: vec2f, id: f32, u: f32) -> vec2f {
    var dir: vec2f = b-a;
    var m: vec2f = vec2f(-dir.y,dir.x);
    var t: f32 = loopTime();
    var wind: vec2f = vec2f(cos(t+id),sin(t+id));
    var v: f32 = 0.0;
    var rate: f32 = 4.171;
    var scale: f32 = 0.149;
    for (var j: i32 = 0; j<8; j++) {
        var p: vec2f = vec2f(u*rate,2.109*id+11.3*f32(j))+wind*0.231;
        v += (noise2(p)-0.5)*scale;
        rate *= 2.247;
        scale *= 0.543;
    }
    return a+dir*u+m*(v*smoothstep(0.0,0.131,u)*(1.0-smoothstep(0.89,1.0,u)));
}
fn draw(pixel: vec2f) -> vec4f {
    var id: i32 = i32(pixel.y);
    var f: f32 = f32(id);
    var u: f32 = floor(pixel.x)/767.0;
    var start: vec2f = vec2f(0.523,0.537);
    var tip: vec2f = vec2f(0.606,0.046);
    var a: vec2f = start;
    var b: vec2f = tip;
    var width: f32 = 1.0;
    if (id==1) { b = vec2f(0.071,0.196); width = 0.81; }
    if (id==2) { a = flashPath(start,tip,0.0,0.263); b = vec2f(0.872,0.237); width = 0.47; }
    if (id==3) { a = flashPath(start,tip,0.0,0.493); b = vec2f(0.408,0.131); width = 0.47; }
    if (id==4) { a = flashPath(start,tip,0.0,0.764); b = vec2f(0.711,0.155); width = 0.31; }
    if (id>=5 && id<10) {
        a = flashPath(start,vec2f(0.071,0.196),1.0,0.151+0.164*(f-5.0));
        b = vec2f(0.157,0.561);
        if (id==6) { b = vec2f(0.314,0.223); }
        if (id==7) { b = vec2f(0.166,0.492); }
        if (id==8) { b = vec2f(0.172,0.121); }
        if (id==9) { b = vec2f(-0.041,0.28); }
        width = 0.351;
    }
    if (id==10) { a = vec2f(-0.018,0.247); b = vec2f(-0.031,0.012); width = 0.617; }
    if (id==11) { a = flashPath(vec2f(-0.018,0.247),vec2f(-0.031,0.012),10.0,0.431); b = vec2f(-0.139,0.113); width = 0.31; }
    if (pixel.x>=768.0) { return vec4f(a,b); }
    return vec4f(flashPath(a,b,f,u),width,hashCell(vec2i(vec2f(f,floor(173.0*u)))));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
