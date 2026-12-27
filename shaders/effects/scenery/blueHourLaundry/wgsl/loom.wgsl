// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    wind: f32,
    lamps: f32,
    wetness: f32,
    twilight: f32,
    focus: f32,
    motes: f32,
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

fn hang(x: f32) -> f32 {
    return 3.071-0.22*sin(0.81*(x+1.19));
}
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318531*fract(uniforms.time);
    var j: f32 = floor(pixel.y/25.0);
    var u: f32 = floor(pixel.x)/48.0;
    var v: f32 = (floor(pixel.y)-j*25.0)/24.0;
    var x: f32 = -0.83+1.211*j+1.198*u;
    var y: f32 = hang(x)-0.043*abs(sin(3.14159265*u));
    var z: f32 = 2.811+0.483*(x+1.19);
    // Sail away from the pins with a delayed twist at the loose hem.
    var gust: f32 = 0.53*sin(t*2.0-v*2.46-j*0.69)+0.31*sin(t*3.0-j*2.49+0.58*u-3.81*v);
    var stream: f32 = (0.72+0.52*gust)*uniforms.wind;
    var fold: f32 = 18.4*u+3.17*j+0.83*sin(2.21*v+1.61*u+2.0*t)+1.81*v*v+v*sin(t+6.1*u);
    var pleat: f32 = 0.112*sin(fold)+0.061*sin(fold*2.31+v*1.71)+0.019*cos(3.73*fold+0.376*v);
    var width: f32 = 1.13+0.081*sin(j*7.61);
    var bow: f32 = (0.189+0.596*stream)*sin(1.94*v);
    x += 0.58*bow+v*v*(0.156+0.069*gust)+v*0.19*pleat;
    y -= width*v*(0.961-0.264*stream)+0.123*v*sin(5.62*u+2.0*t+j)+v*pleat*0.31;
    z -= bow+0.116*v*gust;
    z += pleat*(0.041+0.89*smoothstep(0.0,0.71,v))+0.087*v*v*sin(7.41*u-t);
    return vec4f(x,y,z,pleat);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
