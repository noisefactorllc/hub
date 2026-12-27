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
// Worn flagstones and angular clasts follow the curved stair nosings.
fn draw(pixel: vec2f) -> vec4f {
    var g: vec2f = pixel/vec2f(73.0,61.0)-vec2f(6.0,0.521);
    var x: f32 = g.x;
    var z: f32 = g.y;
    var q: vec2f = vec2f(x-0.307*z,z);
    var band: f32 = fbm(q*2.79);
    var grain: f32 = noise2(q*83.31);
    var ridge: f32 = noise2(q*13.41+vec2f(0.811*band));
    var edge: f32 = lip(z)+0.193*(band-0.5)+0.129*(ridge-0.5);
    var span: f32 = x-edge;
    var mid: f32 = span-1.391-0.47*cos(0.717*z);
    var shoulder: f32 = 0.179+0.81*smoothstep(0.521,1.691,abs(mid));
    var line: f32 = z-4.714+0.069*x+0.223*sin(x*1.41+z*0.771)+0.031*(ridge-0.47)*uniforms.erosion+0.031*band;
    var fx: f32 = x+0.331*sin(0.931*z)+0.041*band;
    var stair: f32 = line/0.471;
    var wear: f32 = 1.0-shoulder;
    var height: f32 = clamp(floor(stair)+smoothstep(0.834-0.191*wear,1.0,fract(stair)),0.0,6.0)*0.147;
    var seam: f32 = min(abs(fract(fx*1.093+floor(stair)*0.481)-0.5),min(fract(stair),1.0-fract(stair)));
    var block: f32 = hashCell(vec2i(vec2f(floor(stair),floor(fx*1.093+floor(stair)*0.481+0.5))));
    var crack: f32 = 1.0-smoothstep(0.011,0.061,seam);
    var worn: f32 = smoothstep(0.21,0.84,band+0.316*(ridge-0.419));
    var outcrop: f32 = smoothstep(0.63,1.61,abs(mid))*smoothstep(0.26,0.671,band);
    var side: f32 = smoothstep(-1.47,-0.19,x)*(1.0-smoothstep(3.7,6.94,z));
    var amount: f32 = (0.71*side+0.071*outcrop)*(1.0-smoothstep(7.81,10.0,z));
    var rock: f32 = max(0.0,1.0-abs(2.0*noise2(q*3.71+vec2f(0.41*band))-1.0));
    var tile: f32 = height+0.028*block-0.019*crack+0.018*worn+0.006*ridge;
    var sand: f32 = height+0.039*band+0.031*shoulder*ridge;
    var relief: f32 = mix(tile,sand,wear*smoothstep(0.31,0.741,band));
    relief += amount*(0.31+0.081*rock+0.053*ridge)+0.003*(grain-0.51);
    relief -= smoothstep(0.39,0.733,-span+0.419)*(0.681+0.31*ridge);
    return vec4f(relief,span,crack,worn);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
