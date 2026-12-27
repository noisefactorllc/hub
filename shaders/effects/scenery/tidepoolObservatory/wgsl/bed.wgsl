// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    revolve: f32,
    tide: f32,
    basalt: f32,
    rain: f32,
    patina: f32,
    ember: f32,
    storm: f32,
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

fn sq(a: f32) -> f32 { return a*a; }
// The tide scours the lower joints more deeply than the exposed crowns.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(0.0,640.0))/768.0*vec2f(14.0,15.0)-vec2f(7.0,1.0);
    var crust: f32 = fbm(p*3.31);
    var grit: f32 = noise2(p*57.0);
    var warp: vec2f = vec2f(crust-0.5,noise2(p*3.71)-0.5);
    var scale: f32 = 0.67+0.39*smoothstep(3.0,7.11,p.y);
    var q: vec2f = vec2f(1.13*p.x+0.217*p.y,1.39*p.y-0.317*p.x)*scale+warp*0.119;
    q += 0.091*vec2f(sin(2.37*p.y+1.73*p.x),sin(1.73*p.x));
    var id: vec2f = floor(q);
    var best: f32 = 100.0;
    var second: f32 = 100.0;
    var key: vec2f = vec2f(0.0);
    for (var i: i32 = 0; i<9; i++) {
        var cell: vec2f = id+vec2f(f32(i%3),f32(i/3))-vec2f(1.0);
        var h: vec2f = vec2f(hashCell(vec2i(cell)),hashCell(vec2i(cell+vec2f(3.0,127.0))));
        var delta: vec2f = q-cell-vec2f(0.251)-h*0.497;
        var d: f32 = dot(delta,delta);
        second = min(second,max(best,d));
        if (d<best) { best = d; key = cell; }
    }
    var a: f32 = hashCell(vec2i(key+vec2f(23.0,19.0)));
    var b: f32 = hashCell(vec2i(key+vec2f(117.0,31.0)));
    var rim: f32 = sqrt(second)-sqrt(best);
    var crack: f32 = 1.0-smoothstep(0.019,0.097,rim);
    var edge: f32 = 1.0-smoothstep(0.011,0.27,rim);
    var beach: f32 = 0.041+0.191*a+0.031*uniforms.basalt-0.071*smoothstep(0.53,0.93,b);
    var inlet: f32 = 1.0-smoothstep(0.649,0.917,abs(p.x-0.551-0.179*p.y-0.137*sin(2.37*p.y)+0.071*warp.x));
    var shelf: f32 = beach+0.017*(crust-0.5)-0.019*edge-0.091*crack;
    shelf += 0.003*grit-0.317*inlet-0.021*sq(sin(3.119*p.y));
    shelf -= smoothstep(7.31,12.31,p.y)*0.511+smoothstep(3.91,5.71,-p.x)*0.41;
    if (p.y< -1.0 || p.x>7.0) {
        // Deep joints divide the lee shore into a second pool and a tidal cut.
        var back: f32 = smoothstep(1.01,2.31,-p.y);
        var lee: f32 = noise2(p*0.67+vec2f(7.41,9.23))-0.5;
        shelf -= 0.47*smoothstep(7.23,10.73,p.x+back*(0.61*sin(p.y*1.21)+0.31*lee));
        shelf -= 0.49*smoothstep(9.19,12.53,-p.y+0.61*sin(0.83*p.x)+0.43*lee);
        var cut: f32 = abs(p.y+5.53+0.83*sin(0.931*p.x)-0.34*cos(1.77*p.x)+0.39*lee);
        var pool: f32 = length(vec2f((p.x+2.63)*0.77,p.y+3.91))+0.31*lee;
        shelf -= back*(0.292*(1.0-smoothstep(0.21,0.79,cut))*smoothstep(1.31,4.21,p.x)+0.209*(1.0-smoothstep(0.51,1.19,pool)));
        shelf -= 0.231*smoothstep(7.031,7.911,p.x)*(1.0-smoothstep(0.29,1.13,abs(p.y-1.97-0.79*sin(p.x*1.197)+0.47*lee)));
    }
    return vec4f(shelf,crust,b,edge);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
