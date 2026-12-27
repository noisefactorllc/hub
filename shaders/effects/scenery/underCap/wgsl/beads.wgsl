// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    filaments: f32,
    fluting: f32,
    spread: f32,
    undulation: f32,
    transmission: f32,
    dew: f32,
    veil: f32,
    focus: f32,
    aperture: f32,
    drift: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn curl(a: f32, t: f32) -> f32 {
    var lobe: f32 = 0.261*sin(3.0*a+0.313*sin(t)+0.71)+0.213*cos(5.0*a+0.57);
    var wave: f32 = 0.111*sin(9.0*a-0.41)+0.083*cos(14.0*a+0.31*sin(2.0*t));
    return lobe+wave+0.037*sin(23.0*a)+0.019*cos(41.0*a);
}
fn border(a: f32) -> f32 {
    return 2.451+0.163*sin(3.0*a-0.971)+0.119*cos(7.0*a-1.31)+0.071*sin(13.0*a+1.0)+0.033*cos(21.0*a);
}

fn rise(r: f32, radius: f32, wave: f32) -> f32 {
    var s: f32 = sat((r-0.43)/(radius-0.43));
    return s*(0.19+0.81*s)*wave+0.091*bell((s-0.889)*11.1)-0.139*bell((s-1.017)*15.11);
}
fn cluster(i: i32) -> vec4f {
    if (i == 0) { return vec4f(1.591,0.0,4.371,1.0); }
    if (i == 1) { return vec4f(-4.871,0.417,8.511,0.751); }
    if (i == 2) { return vec4f(-2.771,0.131,9.971,0.651); }
    if (i == 3) { return vec4f(-1.61,0.0,13.761,0.391); }
    if (i == 4) { return vec4f(1.91,0.0,16.671,0.681); }
    if (i == 5) { return vec4f(5.131,0.0,11.11,0.561); }
    if (i == 6) { return vec4f(-2.217,0.19,-5.301,1.119); }
    if (i == 7) { return vec4f(-6.29,0.359,-3.611,0.579); }
    if (i == 8) { return vec4f(4.891,0.381,-3.731,0.781); }
    if (i == 9) { return vec4f(-5.11,0.317,-10.27,0.731); }
    if (i == 10) { return vec4f(1.713,0.233,-9.571,0.89); }
    if (i == 11) { return vec4f(6.431,0.311,-8.917,0.571); }
    if (i == 12) { return vec4f(-2.631,0.297,-13.319,0.617); }
    return vec4f(3.811,0.383,-15.171,0.681);
}

fn curved(p: vec3f, id: f32, t: f32) -> vec3f {
    var u: f32 = smoothstep(0.0,2.53,p.y);
    var s: f32 = 1.0-2.0*step(0.5,id);
    var lean: f32 = u*(0.039*s+0.107*sin(t+id)+0.173*sin(2.117*p.y+id));
    lean += step(0.5,id)*0.417*sin(1.831*id)*u;
    return vec3f(p.x+lean,p.y,p.z-0.111*u*sin(t+id));
}

// The opposite side of the first stem and the rear stand retain the
// local cap angles, scaled before applying the inverse stalk bend.
fn capDew(idx: f32, t: f32) -> vec4f {
    var k: f32 = idx-168.0;
    var id: f32 = 6.0;
    var u: f32 = k;
    var count: f32 = 56.0;
    var seed: f32 = hashCell(vec2i(vec2f(idx,17.0)));
    var size: f32 = 0.011+0.077*sq(seed);
    var az: f32 = hashCell(vec2i(vec2f(idx,8.0)));
    if (k<56.0) {
        var phi: f32 = 3.141593*(k+az)/28.0;
        if (k<28.0) { id=0.0; }
        else { phi=6.2831853*(k-28.0+az)/28.0; }
        size*=0.37;
        var y: f32 = 0.419+0.951*hashCell(vec2i(vec2f(idx,14.0)));
        var angle: f32 = phi+2.13*id;
        var r: f32 = 0.441+0.217*sq(sat(1.19-y))+0.017*sin(6.0*angle+2.0*y)+0.27*size;
        var pos: vec3f = vec3f(r*cos(phi),y,r*sin(phi));
        var body: vec4f = cluster(i32(id));
        var rest: vec3f = 2.0*pos-curved(pos,id,t);
        return vec4f(body.xyz+body.w*rest,body.w*size*(0.47+0.631*uniforms.dew));
    }
    if (k<112.0) { u=k-56.0; }
    else if (k<144.0) {
        var row: f32 = floor((k-112.0)/16.0);
        u=k-112.0-16.0*row;
        id=7.0+row;
        count=16.0;
    } else {
        var row: f32 = floor((k-144.0)/8.0);
        u=k-144.0-8.0*row;
        id=1.0+row;
        if (id>=6.0) { id+=3.0; }
        count=8.0;
    }
    var body: vec4f = cluster(i32(id));
    var a: f32 = 6.28318530718*(u+0.531*az)/count+0.19*id;
    var phi: f32 = a-2.13*id;
    var radius: f32 = border(a)*(0.851+0.257*uniforms.spread);
    var bead: f32 = size*(0.47+0.631*uniforms.dew);
    var r: f32 = radius-0.028+0.35*bead;
    var wave: f32 = curl(a,t)*(0.47+0.81*uniforms.undulation)+0.151*cos(a+1.13);
    var y: f32 = 2.448+rise(r,radius,wave)-0.32*bead;
    var pos: vec3f = vec3f(r*cos(phi),y,r*sin(phi));
    var rest: vec3f = 2.0*pos-curved(pos,id,t);
    return vec4f(body.xyz+body.w*rest,body.w*bead);
}

fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = phase();
    var idx: f32 = floor(pixel.x);
    if (idx>=168.0) { return capDew(idx,t); }
    var id: f32 = floor(idx/56.0);
    var u: f32 = idx-56.0*id;
    var seed: vec4f = cluster(i32(id));
    var rand: f32 = hashCell(vec2i(vec2f(idx,17.0)));
    var size: f32 = 0.011+0.077*sq(rand);
    var a: f32 = 6.28318530718*(u+0.53*hashCell(vec2i(vec2f(idx,8.0))))/56.0;
    if (id>1.5) {
        id=0.0;
        if (u>36.0) { id=1.0; }
        seed=cluster(i32(id));
        var arc: f32 = u-37.0*id;
        a = 2.731+(arc+0.171*rand)*(0.091+0.017*id)+id*2.13;
        size *= 0.641;
    }
    var phi: f32 = a-2.13*id;
    var r: f32 = border(a)*(0.851+0.257*uniforms.spread)-0.011+0.41*size;
    var y: f32 = 2.442+rise(r,border(a)*(0.851+0.257*uniforms.spread),curl(a,t)*(0.47+0.81*uniforms.undulation)+0.151*cos(a+1.13))-0.371*size;
    if (idx>=56.0 && idx<112.0) {
        id = 0.0;
        seed = cluster(0);
        phi = -0.071-3.117*(u+rand)/56.0;
        y = 0.419+1.111*hashCell(vec2i(vec2f(idx,14.0)));
        size *= 0.33;
        r = 0.441+0.217*sq(sat(1.19-y))+0.017*sin(6.0*phi+2.0*y)+size*0.41;
    }
    var pos: vec3f = vec3f(r*cos(phi),y,r*sin(phi));
    var rest: vec3f = 2.0*pos-curved(pos,id,t);
    return vec4f(seed.xyz+seed.w*rest,seed.w*size*(0.47+0.631*uniforms.dew));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
