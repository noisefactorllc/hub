// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    spray: f32,
    daylight: f32,
    caustics: f32,
    breakers: f32,
    cloudsHigh: f32,
    focus: f32,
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

// A volcanic island rises from an eroded saddle. The ridgelines and the
// small wooded shelves between them share the same light and cast shadows.
fn cone(p: vec2f, w: f32) -> f32 {
    var r: f32 = length(p);
    var a: f32 = atan2(p.y,p.x+0.000001);
    var flutes: f32 = 0.079*cos(a*7.0+r*33.1)+0.073*cos(a*13.0-r*11.3)+0.042*cos(a*29.0);
    var core: f32 = w*r*(1.0+flutes*smoothstep(0.0,0.027,r));
    return exp(-0.711*core-0.091*core*core);
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(408.0,201.0))/768.0;
    var f: f32 = fbm(p*8.41);
    var v: f32 = fbm(p*43.7);
    var jag: f32 = 1.0-abs(v*2.0-1.0);
    var q: vec2f = p+vec2f(0.056*(f-0.5)+0.011*(v-0.5),0.0);
    var mainRidge: f32 = cone(q,3.713)*0.211;
    var a: f32 = cone(q-vec2f(0.013,0.03),33.0)*0.163;
    var b: f32 = cone(q-vec2f(-0.057,-0.026),22.1)*0.131;
    var c: f32 = cone(q-vec2f(0.115,0.045),17.1)*0.116;
    var spur: f32 = cone(q-vec2f(-0.129,-0.078),12.4)*0.119;
    var extra: f32 = cone(q-vec2f(-0.231,0.079),8.71)*0.14;
    var tooth: f32 = cone(q-vec2f(0.041,-0.011),57.0)*0.163;
    var toothB: f32 = cone(q-vec2f(-0.027,0.017),43.1)*0.139;
    var slope: f32 = mainRidge+max(max(tooth,toothB),max(max(a,b),max(c,max(spur,extra))));
    var spine: f32 = 1.0-abs(2.0*f-1.0);
    var ledge: f32 = noise2(p*341.0);
    var h: f32 = slope*(0.801+0.219*spine+0.093*sq(jag))+0.006*ledge+0.019*(v-0.5);
    h -= 0.071+0.166*max(0.0,-p.y);
    return vec4f(h,f,v,ledge);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
