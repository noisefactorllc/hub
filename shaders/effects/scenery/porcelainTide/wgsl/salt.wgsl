// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    azure: f32,
    dunes: f32,
    breach: f32,
    lift: f32,
    gilt: f32,
    sunburst: f32,
    spindrift: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn lap() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn wrap(z: f32) -> f32 { return z-64.0*floor(z/64.0); }

fn daylight() -> vec3f {
    return normalize(vec3f(0.817+0.134*sin(lap()),0.553+0.023*cos(lap()),1.0));
}
fn gauss(d: f32) -> f32 { return exp(-d*d); }

// Position the five wheel-thrown rims along a closed route. A moving
// coordinate frame keeps the same vessel visible until it passes behind.
fn kettle(i: f32) -> vec4f {
    var t: f32 = lap();
    var x: f32 = 1.11*sin(i*4.51)+0.47*cos(i*6.78);
    var y: f32 = -0.191-0.41*uniforms.lift*(0.5-0.5*sin(t+i));
    var z: f32 = 6.43+12.8*i+1.456*sin(4.01*i);
    var r: f32 = 4.97+0.724*cos(4.53*i)+0.24*sin(t+i);
    if (i == 0.0) { x = -0.262; r = 5.69; y = 0.081; z = 5.46; }
    if (i == 1.0) { z = 15.18; r = 5.871; x = -0.873; y -= 0.371; }
    if (i == 2.0) { z = 29.73; y -= 0.56; x = 0.631; r += 0.461; }
    if (i == 3.0) { r += 0.527; y -= 0.93; x = -1.371; }
    return vec4f(x,y,z,r);
}
fn band(i: f32) -> vec4f {
    var t: f32 = lap();
    var w: f32 = 1.412+0.358*cos(8.5*i);
    var halfZ: f32 = 0.453+0.121*sin(9.27*i);
    var yaw: f32 = 0.308*cos(3.07*i+0.35)+0.076*sin(t+2.91*i);
    var lean: f32 = 0.154*cos(4.41*i)+0.085*uniforms.lift*sin(2.0*t+3.33*i);
    if (i == 1.0) { yaw = 0.591; lean = -0.318; w = 1.761; }
    if (i == 2.0) { yaw = -0.31; lean = 0.213; w *= 0.71; }
    if (i == 3.0) { yaw = -0.328; lean = 0.32; }
    return vec4f(w,halfZ,yaw,lean);
}
fn rupture(i: f32) -> f32 {
    if (i == 1.0) { return 0.339+0.184*sin(lap()+0.2); }
    if (i == 2.0) { return -1.21+0.081*cos(lap()*2.0); }
    return 0.671*cos(3.89*i)-0.182*sin(7.2*i)+0.172*sin(lap()*2.0+2.55*i);
}
fn aperture(i: f32) -> f32 {
    if (i == 1.0) { return 0.251+0.211*uniforms.breach; }
    if (i == 3.0) { return 0.431+0.204*uniforms.breach; }
    if (i == 4.0) { return 0.24+0.26*uniforms.breach; }
    return 0.097+0.246*uniforms.breach+0.063*sin(3.0*lap()+1.123*i);
}
fn toArc(p: vec3f, frame: vec4f) -> vec3f {
    var a: vec2f = turn(p.xz,frame.z);
    return vec3f(a.x,turn(vec2f(p.y,a.y),frame.w));
}

fn tileNoise(p: vec2f, count: f32) -> f32 {
    var q: vec2f = vec2f(p.x,p.y*count/64.0);
    var i: vec2f = floor(q);
    var u: vec2f = fract(q);
    u = u*u*(vec2f(3.0)-2.0*u);
    var j: f32 = i.y-count*floor(i.y/count);
    var k: f32 = j+1.0-count*floor((j+1.0)/count);
    return mix(mix(hashCell(vec2i(vec2f(i.x,j))),hashCell(vec2i(vec2f(i.x+1.0,j))),u.x),
               mix(hashCell(vec2i(vec2f(i.x,k))),hashCell(vec2i(vec2f(i.x+1.0,k))),u.x),u.y);
}

fn ergs(p: vec2f) -> f32 {
    var crosswind: f32 = tileNoise(vec2f(0.146*p.x,p.y),6.0);
    var u: f32 = p.y*0.09817477;
    var bank: f32 = smoothstep(2.21,10.91,abs(p.x)+1.93*crosswind);
    var dune: f32 = 0.5+0.5*sin(0.854*p.x+4.0*u+4.11*crosswind);
    var drift: f32 = tileNoise(vec2f(0.436*p.x,p.y),22.0);
    var ridge: f32 = tileNoise(vec2f(0.23*p.x,p.y),11.0);
    var trough: f32 = 2.83*sin(3.0*u+0.51)+0.811*cos(5.0*u+0.31);
    var distanceToTrail: f32 = abs(p.x-trough);
    var field: f32 = smoothstep(0.39,4.73,distanceToTrail);
    var h: f32 = 0.249*(drift-0.34)+0.39*(crosswind-0.53);
    h += (0.37+0.73*uniforms.dunes)*field*(0.121+0.23*ridge+0.207*dune);
    h += bank*(0.36+1.23*uniforms.dunes)*(0.145+0.947*sq(dune)+0.692*crosswind);
    h += 0.023*sin(3.561*p.x+12.0*u+4.2*drift);
    return h;
}

fn draw(pixel: vec2f) -> vec4f {
    var z: f32 = pixel.y/14.0;
    var x: f32 = (pixel.x-384.0)/17.0;
    var h: f32 = ergs(vec2f(x,z));
    var drift: f32 = tileNoise(vec2f(x*2.413,z),118.0);
    var crumb: f32 = tileNoise(vec2f(x*7.31,z),375.0);
    var shelf: f32 = tileNoise(vec2f(0.99*x,z),29.0);
    var strand: f32 = 7.37*x+0.09817477*z*117.0+3.1*drift+11.31*shelf+9.7*sin(0.33*x+0.09817477*z*3.0);
    h += 0.044*(drift-0.5)+0.017*(crumb-0.5);
    h += 0.0091*(sin(strand)+0.237*cos(2.0*strand+0.57))*(0.711+0.29*crumb);
    var p: vec3f = vec3f(x,h,z);
    var sun: vec3f = daylight();
    var shade: f32 = 0.0;
    for (var j: i32 = 0; j < 5; j++) {
        var i: f32 = f32(j);
        var arc: vec4f = kettle(i);
        var rz: f32 = wrap(arc.z-z+5.0)-5.0;
        if (rz > 19.0) { continue; }
        var frame: vec4f = band(i);
        var o: vec3f = toArc(vec3f(x-arc.x,h-arc.y,-rz),frame);
        var rd: vec3f = toArc(sun,frame);
        var d: f32 = -o.z/rd.z;
        var q: vec2f = o.xy+rd.xy*d;
        var r: f32 = length(q);
        var pole: vec2f = vec2f(sin(rupture(i)),cos(rupture(i)));
        var cut: f32 = dot(q,pole)-r*cos(aperture(i));
        var rim: f32 = max(r-arc.w,arc.w-frame.x-r);
        var occ: f32 = max(max(cut*3.1,rim),-d);
        var blur: f32 = 0.051+0.017*max(d,0.0);
        var penumbra: f32 = 1.0-smoothstep(-blur,blur,occ);
        shade = max(shade,penumbra);
        var nearRim: f32 = length(toArc(vec3f(x-arc.x,h-arc.y,-rz),frame).xy);
        var base: f32 = max(nearRim-arc.w,arc.w-frame.x-nearRim);
        var border: f32 = length(max(vec2f(base,abs(o.z)-frame.y),vec2f(0.0)));
        shade = max(shade,0.89*gauss(border*3.6));
    }
    return vec4f(h,shade,drift,crumb);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
