// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    surge: f32,
    altitude: f32,
    sunrays: f32,
    kelpGlow: f32,
    clarity: f32,
    school: f32,
    plankton: f32,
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
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn wrapMod(x: f32, m: f32) -> f32 { return x-m*floor(x/m); }
fn reefCenterX(z: f32) -> f32 {
    var a: f32 = z*0.2617993878;
    return 0.67*sin(a)-0.391*cos(2.0*a+0.5)+0.11*sin(3.0*a);
}
fn coarse(p: vec2f, count: f32) -> f32 {
    var i: vec2f = floor(p);
    var f: vec2f = fract(p);
    var x: vec2f = f*f*(vec2f(3.0)-2.0*f);
    var lo: f32 = wrapMod(i.y,count);
    var hi: f32 = wrapMod(i.y+1.0,count);
    return mix(mix(hashCell(vec2i(vec2f(i.x,lo))),hashCell(vec2i(vec2f(i.x+1.0,lo))),x.x),mix(hashCell(vec2i(vec2f(i.x,hi))),hashCell(vec2i(vec2f(i.x+1.0,hi))),x.x),x.y);
}

// The channel is lined with worn blocks. Choose the highest lip
// and keep the distance to the next one to shade narrow overlaps.
fn shingle(p: vec2f, rep: f32) -> vec3f {
    var u: vec2f = p*(rep/24.0);
    var center: vec2f = floor(u);
    var first: f32 = 0.0;
    var second: f32 = 0.0;
    var face: f32 = 0.0;
    for (var j: i32 = 0; j<9; j++) {
        var i: vec2f = center+vec2f(f32(j%3),f32(j/3))-vec2f(1.0);
        var id: vec2f = vec2f(i.x,wrapMod(i.y,rep));
        var seed: f32 = hashCell(vec2i(id));
        var q: vec2f = u-i-vec2f(hashCell(vec2i(id+vec2f(59.0))),hashCell(vec2i(id+vec2f(33.0))));
        q = turn(q,5.18*seed);
        q.y *= 0.931+0.391*seed;
        var width: f32 = 0.497+0.337*hashCell(vec2i(id+vec2f(113.0)));
        var h: f32 = sqrt(max(0.0,sq(width)-dot(q,q)));
        var cap: f32 = (0.611+0.431*seed)*min(h,0.693*width+0.19*q.x);
        if (cap>first) { second = first; first = cap; face = seed; }
        else { second = max(second,cap); }
    }
    return vec3f(first*24.0/rep,face,first-second);
}
fn draw(pixel: vec2f) -> vec4f {
    var q: vec2f = (pixel-vec2f(168.0,1.0))/21.0;
    var x: f32 = abs(q.x-reefCenterX(q.y));
    var drift: f32 = coarse(q*vec2f(0.78,0.75),18.0);
    var steppe: f32 = coarse(q*vec2f(1.24,1.25),30.0);
    var grit: f32 = coarse(q*14.0,336.0);
    var bank: f32 = smoothstep(1.07,4.71,x+1.171*(drift-0.52));
    var ledge: f32 = 0.19*coarse(q*4.0,96.0)+0.37*steppe;
    var a: vec3f = shingle(q,19.0);
    var b: vec3f = shingle(q,69.0);
    var c: vec3f = shingle(q+vec2f(1.71,-0.39),8.0);
    var rough: f32 = smoothstep(0.36,1.91,x+0.325*steppe);
    var rift: f32 = smoothstep(0.35,0.531,steppe)*0.211+smoothstep(0.62,0.71,steppe)*0.132;
    var h: f32 = -0.371+0.697*bank+1.67*smoothstep(4.97,7.91,x);
    h += (0.67+0.33*rough)*(0.59*ledge+0.61*drift-0.43+0.53*rift+0.517*a.x+0.36*b.x);
    h += (0.267+0.311*rough)*c.x+0.057*(grit-0.39);
    h += 0.021*(coarse(q*27.0,648.0)-0.37);
    var shelf: f32 = smoothstep(5.04,7.83,x+1.23*(drift-0.5)+0.27*grit);
    var spur: f32 = 0.73+2.47*coarse(q*0.5,12.0)+1.07*steppe;
    h = min(6.791,h+shelf*spur);
    return vec4f(h,a.y+0.273*b.y,0.37+0.63*sat(2.9*a.z+1.74*b.z),grit);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
