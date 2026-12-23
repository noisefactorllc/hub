// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    dawn: f32,
    patina: f32,
    mist: f32,
    rings: f32,
    ripples: f32,
    petals: f32,
    motes: f32,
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
fn ridge(d: f32, w: f32) -> f32 { return exp(-sq(d/w)); }
fn flank(x: f32) -> f32 { return mix(-1.0,1.0,step(0.0,x)); }
fn safeUnit(p: vec3f) -> vec3f { return p*inverseSqrt(max(1.0e-12,dot(p,p))); }

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn camera() -> vec3f {
    var t: f32 = clockPhase();
    return vec3f((uniforms.travel-0.5)*1.72,0.638+0.29*(uniforms.altitude-0.5)+0.033*sin(3.0*t),1.96*(uniforms.approach-0.5));
}

fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = clockPhase();
    var upright: f32 = 1.0-smoothstep(0.6,1.48,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = turn((uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.16),0.014*sin(2.0*t));
    var yz: vec2f = turn(vec2f(p.y,0.989+0.028*upright),-0.096-0.068*upright+0.016*cos(2.0*t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.084*(uniforms.travel-0.5)-0.205*upright+0.014*sin(t));
    return normalize(vec3f(xz.x,yz.x,xz.y));
}
fn sunway() -> vec3f {
    return normalize(vec3f(-0.367,0.142+0.168*uniforms.dawn,1.0));
}

// Floating leaves are anchored in the lake. Small rotations, lift and
// translation have independent phases and retrace the same closed orbit.
fn draw(pixel: vec2f) -> vec4f {
    var i: i32 = i32(pixel.y);
    var k: f32 = f32(i);
    var t: f32 = clockPhase();
    var id: f32 = hashCell(vec2i(vec2f(k,11.0)));
    var seed: f32 = hashCell(vec2i(vec2f(k,116.0)));
    var side: f32 = 1.0-4.0*fract(k*0.5);
    var row: f32 = floor(k/8.0);
    var lane: f32 = f32((i/2)%4);
    var z: f32 = 1.29+row*0.574+0.461*seed;
    var x: f32 = 0.71+0.461*z+0.36*sin(1.91*z+0.61*side)+0.59*lane+0.283*id;
    var rad: f32 = 0.172+0.251*hashCell(vec2i(vec2f(k,27.0)));
    var bloom: f32 = 0.0;
    if (i==0) { x = 1.963; z = 2.951; bloom = 0.918; rad = 0.243; }
    if (i==1) { x = 2.379; z = 2.903; bloom = 1.123; rad = 0.26; }
    if (i==2) { x = 3.271; z = 4.431; bloom = 0.817; }
    if (i==3) { x = 3.751; z = 5.481; bloom = 0.769; }
    if (i==4) { x = 1.763; z = 1.974; rad = 0.462; }
    if (i==5) { x = 1.987; z = 1.943; rad = 0.281; }
    if (i==6) { x = 1.309; z = 1.169; rad = 0.386; }
    if (i==7) { x = 1.421; z = 1.327; rad = 0.226; }
    if (i==9) { x = 2.171; z = 3.057; bloom = -0.55; rad = 0.126; }
    if (i==16) { x = 2.744; z = 3.239; bloom = -0.62; }
    if (i==23) { x = 2.169; z = 2.457; rad = 0.236; }
    if (i==11) { x = 2.62; z = 3.971; rad = 0.29; bloom = 0.842; }
    if (i==8) { x = 1.483; z = 1.911; rad = 0.31; }
    if (i==19) { x = 3.51; z = 3.674; rad = 0.31; }
    if (i==13) { x = 2.471; z = 1.681; rad = 0.34; }
    if (i==17) { x = 2.312; z = 2.161; rad = 0.177; }
    if (i==71) { x = 1.683; z = 2.167; rad = 0.205; }
    if (i==73) { x = 1.581; z = 1.683; rad = 0.181; }
    var a: f32 = id*161.27;
    var pos: vec2f = vec2f(side*x,z)+0.063*vec2f(cos(t+a),sin(2.0*t+a));
    var r: f32 = rad*(0.67+0.53*uniforms.petals);
    var h: f32 = 0.009+0.004*sin(3.0*t+a);
    if (pixel.x<1.0) { return vec4f(pos.x,h,pos.y,r); }
    var tilt: f32 = sq(seed)*r*0.133;
    var arch: f32 = r*(0.033+0.091*seed);
    return vec4f(a+0.133*sin(t+a),tilt,arch,bloom*(0.61+0.58*uniforms.petals));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
