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
    traffic: f32,
    wave: f32,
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




// Tangent and position on the same closed crossing drive the boats
// and the wakes they leave in the shared wave field.
fn crossing(k: f32, phase: f32) -> vec4f {
    var shift: f32 = 0.84*(uniforms.traffic-0.5);
    var a: f32 = phase*(1.0+step(0.5,k))+2.73*k-0.71+shift;
    var radius: vec2f = vec2f(6.82+2.06*k,4.13);
    var root: vec2f = vec2f(-1.2,18.75);
    if (k == 1.0) { root = vec2f(-12.4,32.6); }
    if (k == 2.0) { root = vec2f(6.1,43.4); }
    var spot: vec2f = root-radius*vec2f(sin(a),cos(a));
    var tangent: vec2f = normalize(radius*vec2f(-cos(a),sin(a)));
    return vec4f(spot,tangent);
}

fn draw(px: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var p: vec2f = (px-vec2f(448.0,48.0))*0.045;
    p.y += 2.14*max(p.y-18.0,0.0);
    var flow: vec2f = vec2f(cos(t),sin(t));
    var windBand: f32 = noise2(p*vec2f(0.37,0.95)-flow);
    var roll: f32 = fbm(p*vec2f(0.91,1.47)+flow*0.71+vec2f(windBand));
    var phase: f32 = 4.41*p.y+1.47*p.x-4.0*t+3.49*roll+2.28*windBand;
    var gust: f32 = sin(phase)+0.63*sin(7.94*p.x-5.91*p.y+6.0*t+3.97*roll);
    var swell: f32 = 0.21*(roll-0.5)+0.048*gust+0.024*sin(13.67*p.y-4.23*p.x-7.0*t+gust);
    swell += 0.069*(noise2(p*vec2f(2.84,5.12)+vec2f(2.1*roll)-flow*1.21)-0.5);
    var foam: f32 = 0.0;
    var wake: f32 = 0.0;
    for (var j: i32 = 0; j < 3; j++) {
        var k: f32 = f32(j);
        var boat: vec4f = crossing(k,t);
        var d: vec2f = p-boat.xy;
        var x: f32 = dot(boat.zw,d);
        var y: f32 = dot(vec2f(-boat.w,boat.z),d);
        var trail: f32 = max(-x,0.0);
        var behind: f32 = max(0.0,2.88-x);
        var major: f32 = 6.82+2.06*k;
        var invSpeed: f32 = length(boat.zw/vec2f(major,4.13));
        var bend: f32 = 4.13*major*invSpeed*invSpeed*invSpeed;
        var side: f32 = y+0.5*bend*sq(trail)/(1.0+0.61*bend*trail);
        var arm: f32 = abs(side)-0.42-0.259*behind+0.21*(roll-0.5);
        var arms: f32 = exp(-abs(arm)*(3.1-0.086*min(behind,13.0)))*smoothstep(-2.95,-0.71,-x)*exp(-0.117*behind);
        var wash: f32 = exp(-sq(side/(0.8+0.19*behind)))*smoothstep(1.69,3.9,-x)*exp(-0.158*trail);
        var spray: f32 = exp(-sq(1.29*(x-2.79))-sq(y*0.72));
        foam = max(foam,2.61*arms+1.79*wash+2.01*spray);
        wake += 0.147*arms*cos(arm*8.22)+0.071*wash*gust+0.107*spray;
    }
    var quay: f32 = abs(p.x+0.819*p.y-1.25)*0.774;
    var burst: f32 = 0.42+0.41*cos(t*3.0+1.96*p.y)+0.27*roll;
    var front: f32 = 0.41+0.25*sin(2.7*p.y-3.0*t)+0.53*roll;
    var surge: f32 = exp(-sq((quay-front)*2.37))*burst;
    var breaker: f32 = exp(-sq((quay-front-0.29-0.28*windBand)*4.13))*burst;
    var height: f32 = 0.049+swell*(0.45+0.74*uniforms.wave)+wake+0.154*surge+0.048*breaker;
    var farFade: f32 = (1.0-smoothstep(47.0,60.0,p.y))*(1.0-smoothstep(15.4,19.92,abs(p.x)));
    return vec4f(mix(0.049,clamp(height,-0.215,0.36),farFade),(foam+0.83*surge+0.41*breaker)*farFade,roll,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
