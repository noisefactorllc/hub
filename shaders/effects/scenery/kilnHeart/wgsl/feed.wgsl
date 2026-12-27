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
    incline: f32,
    lift: f32,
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

fn turnTime() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(a: f32) -> f32 { return exp(-a*a); }
fn sideOf(x: f32) -> f32 { return 2.0*step(0.0,x)-1.0; }
fn reciprocal(x: f32) -> f32 { return sideOf(x)/max(0.00000001,abs(x)); }
fn inverseRay(d: vec3f) -> vec3f {
    return (2.0*step(vec3f(0.0),d)-vec3f(1.0))/max(abs(d),vec3f(0.00000001));
}
fn camera() -> vec3f {
    return vec3f(2.717*(uniforms.travel-0.5),2.719+0.93*(uniforms.altitude-0.5),2.19*(uniforms.approach-0.5));
}
fn sun() -> vec3f { return vec3f(-0.213,1.0,0.171); }
fn projectSun(p: vec3f) -> vec2f {
    return (p.xz-p.y*sun().xz-vec2f(0.0,14.31))/12.0;
}
// The tilt frame carries the tooth roots, heated rims, suspension
// and discharge nozzles. Only the rim and teeth turn in this frame.
fn wheelR(k: f32) -> f32 { return 1.817+1.907*k; }
fn wheelA(k: f32) -> f32 {
    return (uniforms.incline-0.51)*(0.173-0.049*k)*cos(2.91*k)+0.023*sin(turnTime()+k*2.1);
}
fn spin(k: f32) -> f32 {
    var t: f32 = turnTime();
    return t*(1.0-4.0*fract(0.5*k))+0.079*sin(3.0*t+k)+0.191*k;
}
fn gauge(k: f32) -> f32 { return 0.193+0.061*k; }
fn wheel(k: f32) -> vec3f {
    return vec3f(0.0,5.371+1.373*k+0.719*(uniforms.lift-0.5),14.31);
}
fn axial(k: f32) -> vec3f {
    var a: f32 = wheelA(k);
    return vec3f(0.0,cos(a),sin(a));
}
fn radiusAxis(k: f32, theta: f32) -> vec3f {
    var a: f32 = wheelA(k);
    return vec3f(cos(theta),-sin(theta)*sin(a),sin(theta)*cos(a));
}
// Feed points are attached to the fixed collars while each ring turns.
fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.y);
    var side: f32 = 1.0-2.0*f32(i%2);
    var j: f32 = f32(i);
    if (i>=17) {
        var x: f32 = 0.171+0.117*(j-18.5);
        var z: f32 = 14.31-sqrt(sq(4.047)-sq(x));
        if (pixel.x<1.0) { return vec4f(x,2.09,z,0.027+0.021*bell(j-18.5)); }
        return vec4f(0.113*(j-18.5)+0.131,-0.113,0.0,0.0);
    }
    if (i>=15) {
        if (pixel.x<1.0) { return vec4f(side*4.181,3.451,9.91,0.071); }
        return vec4f(-side*0.491,0.0,0.0,0.0);
    }
    var k: f32 = floor(j/5.0);
    var a: f32 = -1.571+f32(i%5)*1.256637061+0.173*(k-2.0);
    var radial: vec3f = radiusAxis(k,a);
    var axis: vec3f = axial(k);
    var root: vec3f = wheel(k)+radial*(wheelR(k)+0.039)-axis*(gauge(k)+0.391);
    var r: f32 = 0.011;
    if (i==1) { r = 0.163; }
    if (i==2) { r = 0.051; }
    if (i==6 || i==9 || i==11 || i==14) { r = 0.029; }
    if (pixel.x<1.0) { return vec4f(root,r); }
    var shift: vec2f = -0.081*radial.xz;
    return vec4f(shift,2.09*(1.0-step(2.0,k)),0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
