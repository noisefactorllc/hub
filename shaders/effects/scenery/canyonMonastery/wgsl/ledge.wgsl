// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    erosion: f32,
    lamps: f32,
    sunlight: f32,
    haze: f32,
    motes: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var pathTex: texture_2d<f32>;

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
fn camera() -> vec3f {
    var t: f32 = tau();
    var z: f32 = 3.931*uniforms.approach-2.661;
    return vec3f(-1.691+0.601*(uniforms.travel-0.5)-0.307*z+0.131*sin(2.0*t),1.871+0.741*uniforms.altitude+0.056*sin(8.0*t),z);
}
fn viewRay(uv: vec2f) -> vec3f {
    var t: f32 = tau();
    var tall: f32 = 1.0-smoothstep(0.67,1.49,uniforms.resolution.x/uniforms.resolution.y);
    var p: vec2f = (uv-vec2f(0.5))*uniforms.resolution/min(uniforms.resolution.y,uniforms.resolution.x*1.241);
    p = turn(p,0.019*sin(2.0*t)-0.016*cos(t));
    var yz: vec2f = turn(vec2f(p.y,1.029-0.347*tall),0.011+0.061*(0.5-uniforms.altitude)+0.026*cos(t));
    var xz: vec2f = turn(vec2f(p.x,yz.y),0.202-0.098*(uniforms.travel-0.5)-0.154*tall);
    return normalize(vec3f(xz.x,yz.x,xz.y));
}


fn keyLight() -> vec3f { return normalize(vec3f(-1.131,0.417,1.0)); }
fn faceX(z: f32) -> f32 { return 3.917-0.307*z; }
fn lip(z: f32) -> f32 {
    return -4.421+0.594*sin(0.841*z+0.33)+0.151*sin(1.78*z)+0.49*smoothstep(5.7,8.7,z);
}
fn meander(z: f32) -> f32 {
    return -12.97-0.494*z+3.831*sin(z*0.251+0.781)+1.13*sin(0.413*z)+1.317*sin(0.586*z);
}
fn bench(z: f32) -> f32 {
    return -3.01*smoothstep(14.71,18.41,z)-4.33*smoothstep(17.13,34.71,z)-3.69*smoothstep(34.71,41.19,z)-3.14*smoothstep(41.19,60.0,z);
}

fn trailAt(p: vec2f) -> vec4f {
    var q: vec2f = (p+vec2f(6.0,0.521))*vec2f(73.0,61.0)-vec2f(0.5);
    var over: f32 = min(q.x,0.0)/73.0;
    q = clamp(q,vec2f(0.0),vec2f(510.99,830.99));
    var i: vec2i = vec2i(floor(q));
    var f: vec2f = fract(q);
    var a: vec4f = mix(textureLoad(pathTex,i,0),textureLoad(pathTex,i+vec2i(1,0),0),f.x);
    var b: vec4f = mix(textureLoad(pathTex,i+vec2i(0,1),0),textureLoad(pathTex,i+vec2i(1),0),f.x);
    return mix(a,b,f.y)+vec4f(0.0,over,0.0,0.0);
}
fn draw(pixel: vec2f) -> vec4f {
    var id: f32 = floor(pixel.x);
    var seed: f32 = hashCell(vec2i(vec2f(id,13.0)));
    var rand: f32 = hashCell(vec2i(vec2f(id,27.0)));
    var z: f32 = 1.82+0.64*id+0.411*rand;
    var r: f32 = 0.121+0.353*seed;
    if (id==2.0 || id==6.0) { r = 0.489; }
    if (id==0.0) { r = 0.449; }
    var edge: f32 = lip(z)+0.071*rand+0.12*seed+1.091*r+0.069;
    if (id>=15.0) {
        z = 1.211+0.691*(id-15.0)+0.21*seed;
        r = 0.311+0.89*rand;
        edge = -0.463-0.781*seed+0.43*sin(z);
    }
    if (id==0.0) { edge += 0.497*r+0.071; }
    var h: f32 = trailAt(vec2f(edge,z)).x;
    var x: f32 = faceX(z)+edge;
    if (pixel.y>1.0) { return vec4f(seed,rand,h,uniforms.erosion); }
    var seat: f32 = 0.369;
    if (id==0.0) { seat = 0.197; }
    return vec4f(x,h-seat*r,z,r);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
