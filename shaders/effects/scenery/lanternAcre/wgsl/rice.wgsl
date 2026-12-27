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
    draft: f32,
    flame: f32,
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

fn fbm(q: vec2f) -> f32 {
    var p: vec2f = q;
    var a: f32 = 0.51;
    var v: f32 = 0.0;
    for (var i: i32 = 0; i < 6; i++) {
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

// Each row describes an arch in world space. Its horizontal velocity
// is constant and the vertical component bends under the grain weight.
fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.y);
    var j: i32 = i;
    if (i>=12 && i<24) { j = i-12; }
    var f: f32 = f32(j);
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var a: f32 = hashCell(vec2i(vec2f(f,28.0)));
    var b: f32 = hashCell(vec2i(vec2f(f,61.0)));
    var c: f32 = hashCell(vec2i(vec2f(f,93.0)));
    var k: f32 = hashCell(vec2i(vec2f(f,71.0)));
    var wind: f32 = 0.061*sin(t+1.4*k)+0.017*cos(3.0*t+5.3*b);
    var x: f32 = -1.881+0.902*(a-0.5);
    var z: f32 = 1.767+0.61*b;
    var h: f32 = 0.79+1.337*c;
    var span: f32 = 1.179*(k-0.417);
    var sag: f32 = 0.673+1.353*a;
    if (j>=24 && j<29) {
        x -= 0.548;
        span = 0.891*k;
        h = 1.769+0.775*a;
        sag = 0.571+0.333*b;
    }
    var radius: f32 = 0.012+0.022*a;
    if (j>=69 && j<104) {
        x = -0.779+0.631*(a-0.5);
        z = 1.721+0.46*b;
        h *= 0.456;
        span *= 0.637;
        sag *= 0.73;
    }
    if (j>=104 && j<130) {
        x = 0.651+0.237*(a-0.5);
        z = 2.283+0.261*b;
        h *= 0.291;
        span *= 0.336;
        sag *= 0.42;
        radius *= 0.53;
    }
    if (j>=130) {
        x = -2.777+0.523*a;
        z = 3.24+1.29*b;
        h *= 0.76;
        radius *= 0.687;
    }
    var origin: vec3f = vec3f(x,0.0,z);
    var v: vec3f = vec3f(span+wind,h+0.667*sag,0.674*(b-0.46));
    if (i<24) {
        var close: bool = j<7;
        origin = vec3f(-1.971+0.428*(a-0.5),0.0,1.641+0.491*b);
        var rise: f32 = 1.131+0.293*c;
        if (!close) {
            origin = vec3f(-0.684+0.429*(a-0.5),0.0,1.696+0.361*b);
            rise = 0.364+0.327*c;
        }
        sag = rise*(0.441+0.281*b);
        v = vec3f(0.199+wind+0.31*(k-0.5),rise+sag,0.137*(b-0.37));
        radius = 0.00571;
        if (i<12) {
            origin += v-vec3f(0.0,sag,0.0);
            var side: f32 = 1.0;
            if (i==1 || i==3 || i==9) { side = -1.0; }
            v = vec3f((0.409+0.501*a)*side+wind,0.199+0.316*c+wind,0.26*(k-0.5));
            sag = v.y+0.377+0.231*k;
            radius = 0.026;
        }
    }
    if (pixel.x<1.0) { return vec4f(origin,radius); }
    if (pixel.x<2.0) { return vec4f(v,sag); }
    return vec4f(a,b,c,k);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
