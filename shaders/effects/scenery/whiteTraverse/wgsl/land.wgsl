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
    arc: f32,
    drift: f32,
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

// Melt hollows overlap like imbricated scales. The long axis follows
// the curl of the ice. Cache depth, the lip and the exposed flank.
fn melt(q: vec2f) -> vec3f {
    var bend: f32 = 0.217*sin(q.x*1.71+q.y*0.811)+0.211*noise2(q*1.131);
    var uv: vec2f = vec2f(q.x*0.847+bend,(q.y+q.x*0.34)*1.581+0.317*bend);
    var best: f32 = 2.0;
    var other: f32 = 2.0;
    var side: f32 = 0.0;
    for (var j: i32 = 0; j < 3; j++) {
        var row: f32 = floor(uv.y)+f32(j)-1.0;
        var w: f32 = uv.x+row*0.5;
        for (var i: i32 = 0; i < 3; i++) {
            var x: f32 = floor(w)-1.0+f32(i);
            var id: vec2f = vec2f(x,row);
            var h: f32 = hashCell(vec2i(id));
            var k: f32 = hashCell(vec2i(id+vec2f(37.0,17.0)));
            var c: vec2f = vec2f(w-x,uv.y-row)-vec2f(0.5)-0.417*(vec2f(h,k)-vec2f(0.5));
            c.y += 0.317*sq(c.x);
            var d: f32 = dot(c,c);
            if (d<best) { other=best; best=d; side=c.y; }
            else { other=min(other,d); }
        }
    }
    var ridge: f32 = sqrt(other)-sqrt(best);
    var gouge: f32 = smoothstep(0.0,0.419,ridge);
    var d: f32 = 0.139*(gouge-0.571)+0.077*(noise2(uv*3.171)-0.5);
    return vec3f(d,exp(-19.0*ridge),side*gouge);
}

fn heightAt(p: vec2f, t: f32) -> f32 {

    var uv: vec2f = p*vec2f(0.56,1.11);
    var plate: f32 = abs(fbm(uv)-0.47);
    return 0.157+0.317*plate+0.039*noise2(uv*6.0)+0.281*smoothstep(1.4,6.0,abs(p.x));
}

// The wind scours the lee faces into shallow flutes and intermittent fissures.
fn snowFlute(p: vec2f) -> vec3f {
    var along: f32 = p.y+0.39*p.x;
    var bend: f32 = 0.511*sin(0.417*p.x)+0.321*sin(0.91*along+0.17*p.x);
    var scallop: f32 = noise2(vec2f(0.311*p.x,along*0.793)+vec2f(3.17,1.73));
    var reach: f32 = max(abs(p.x)-26.88,max(-7.224-p.y,p.y-35.784));
    var ridge: f32 = smoothstep(0.0,3.11,reach);
    var seam: f32 = abs(sin(0.871*along+0.43*bend+0.19*scallop));
    var cut: f32 = (1.0-smoothstep(0.009,0.21,seam))*smoothstep(0.271,0.731,scallop);
    var gust: f32 = 0.5+0.5*sin(4.17*along+1.731*bend+2.317*scallop);
    return vec3f(ridge,cut,gust);
}
fn draw(pixel: vec2f) -> vec4f {
    // Keep the melt chart uniform. Only the outer snow cells grow with distance.
    var logical: vec2f = pixel-vec2f(192.0,576.0);
    var base: vec2f = logical-vec2f(0.5);
    var span: vec2f = base-clamp(base,vec2f(-32.0,-416.0),vec2f(671.0,543.0));
    var p: vec2f = (logical-vec2f(320.0,86.0)+0.081*span*abs(span))*0.084;
    var t: f32 = fract(uniforms.time)*6.28318530718;
    var h: f32 = heightAt(p,t);
    if (abs(p.x)>26.88 || p.y< -7.224 || p.y>35.784) {
        var flute: vec3f = snowFlute(p);
        var outer: f32 = smoothstep(24.0,45.0,max(abs(p.x),abs(p.y)));
        var wind: f32 = noise2(vec2f(p.x*0.139,(p.y+0.39*p.x)*0.273));
        var swell: f32 = 1.481*sq(wind)+0.317*flute.z;
        var gouge: f32 = (0.239+0.77*outer)*flute.y;
        h += flute.x*(0.059*sq(flute.z)-gouge+outer*swell);
    }
    return vec4f(h,melt(logical/32.0-vec2f(6.0,4.0)));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
