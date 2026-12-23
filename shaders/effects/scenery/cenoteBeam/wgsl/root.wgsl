// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    drift: f32,
    altitude: f32,
    sunbeam: f32,
    clarity: f32,
    caustics: f32,
    ripples: f32,
    foliage: f32,
    mist: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var rimTex: texture_2d<f32>;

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

fn tau() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn sunSlope() -> vec2f { return vec2f(0.419,0.604); }
fn airSun() -> vec3f { return normalize(vec3f(sunSlope().x,1.0,sunSlope().y)); }
fn underwaterSun() -> vec3f { return -refract(-airSun(),vec3f(0.0,1.0,0.0),0.75019); }
fn camera() -> vec3f {
    var t: f32 = tau();
    return vec3f((uniforms.drift-0.5)*3.19+0.19*sin(t),1.41+1.07*(uniforms.altitude-0.5)+0.069*cos(t),-8.217+0.491*sin(t-0.51));
}
fn sight(uv: vec2f) -> vec3f {
    var eye: vec3f = camera();
    var fwd: vec3f = normalize(vec3f(-0.071+0.269*eye.x,2.541+0.27*(eye.y-1.4),2.37)-eye);
    var right: vec3f = normalize(cross(vec3f(0.0,1.0,0.0),fwd));
    var up: vec3f = cross(fwd,right);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.257);
    return normalize(fwd*0.859+p.x*right+p.y*up);
}
fn smin(a: f32, b: f32, k: f32) -> f32 {
    var h: f32 = sat(0.5+0.5*(b-a)/k);
    return mix(b,a,h)-k*h*(1.0-h);
}
fn aperture(p: vec2f) -> f32 {
    var v: vec2f = (p-vec2f(0.391,3.271))*vec2f(0.893,0.899);
    var u: f32 = v.x/max(0.00001,abs(v.x)+abs(v.y));
    var j: f32 = 1024.0*(1.0+u);
    if (v.y<0.0) { j = 1024.0*(3.0-u); }
    var span: vec2f = textureLoad(rimTex,vec2i(i32(j)%4096,0),0).xy;
    return mix(span.x,span.y,fract(j))-length(v);
}
// Follow the fractured boundary upward. Bundles converge in forks at
// the lip, then splinter into independently swaying strands below it.
fn draw(pixel: vec2f) -> vec4f {
    var stem: i32 = i32(pixel.x);
    var k: f32 = f32(stem);
    var bundle: f32 = f32(stem/8);
    var y: f32 = pixel.y/32.0;
    var seed: f32 = hashCell(vec2i(vec2f(k,7.0)));
    var seed2: f32 = hashCell(vec2i(vec2f(k,41.0)));
    var side: f32 = 1.0-2.0*f32(i32(bundle)%2);
    var angle: f32 = -0.631+0.791*floor(bundle*0.5)+0.517*(seed2-0.5)+0.239*side;
    var dir: vec2f = vec2f(cos(angle)*side,sin(angle));
    var origin: vec2f = vec2f(0.391,3.271);
    var radius: f32 = 3.1+aperture(origin+dir*vec2f(3.1/0.893,3.1/0.899));
    var anchor: vec2f = origin+dir*vec2f(1.0/0.893,1.0/0.899)*radius;
    var t: f32 = tau();
    var lengthY: f32 = 6.317-y;
    var flare: f32 = smoothstep(-0.19,1.471,lengthY);
    var fall: f32 = sat(lengthY*0.213);
    var sway: f32 = 0.053*cos(t+0.61*k-1.719*y)+0.031*sin(t*2.0+1.271*k+1.417*y);
    var wiggle: vec2f = vec2f(0.139*sin(1.13*y+k)+0.027*cos(4.7*y+k*1.13),0.189*cos(y*1.37+2.13*k));
    var pos: vec2f = anchor+dir*(0.531-(0.671+0.479*seed)*flare);
    pos += wiggle*flare+fall*vec2f(sway,0.71*sway);
    var endY: f32 = 6.291*seed2;
    if (stem%5==2 || (side>0.0 && stem%3==1)) { endY = -0.111; }
    var thick: f32 = (0.009+0.032*sq(seed))*(0.67+0.037*y+0.61*(1.0-flare));
    thick *= smoothstep(endY-0.161,endY+0.711,y);
    return vec4f(pos,thick,seed);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
