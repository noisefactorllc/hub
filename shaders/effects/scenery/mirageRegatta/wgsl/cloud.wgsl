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
@group(0) @binding(1) var fieldTex: texture_2d<f32>;

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }
fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn tau() -> f32 { return fract(uniforms.time)*6.28318530718; }
fn bell(x: f32) -> f32 { return exp(-x*x); }

fn weather(p: vec2f) -> vec4f {
    var uv: vec2f = fract(p/512.0)*512.0;
    var a: vec2i = vec2i(floor(uv))%vec2i(512);
    var b: vec2i = (a+vec2i(1))%vec2i(512);
    var f: vec2f = fract(uv);
    var r: vec4f = mix(textureLoad(fieldTex,a,0),textureLoad(fieldTex,vec2i(b.x,a.y),0),f.x);
    var s: vec4f = mix(textureLoad(fieldTex,vec2i(a.x,b.y),0),textureLoad(fieldTex,b,0),f.x);
    return mix(r,s,f.y);
}
fn vapor(p: vec3f) -> f32 {
    var i: vec3f = floor(p);
    var f: vec3f = fract(p);
    f = f*f*(vec3f(3.0)-2.0*f);
    var slice: vec2f = i.xy+vec2f(37.0,131.0)*i.z+f.xy;
    var v: vec2f = weather(slice).xy;
    return mix(v.x,v.y,f.z)-0.5;
}
fn lobes(p: vec3f) -> f32 {
    var s: f32 = length((p-vec3f(0.0,0.197,0.031))*vec3f(0.91,1.0,1.31))-0.221;
    s = min(s,length(p-vec3f(-0.109,0.306,0.007))-0.106);
    s = min(s,length(p-vec3f(-0.031,0.393,0.061))-0.091);
    s = min(s,length(p-vec3f(0.091,0.297,0.017))-0.136);
    s = min(s,length(p-vec3f(0.197,0.193,-0.071))-0.139);
    s = min(s,length((p-vec3f(-0.271,0.171,0.0))*vec3f(0.661,1.0,1.0))-0.119);
    s = min(s,length((p-vec3f(0.511,0.109,0.0))*vec3f(0.739,1.0,1.0))-0.097);
    s = min(s,length(p-vec3f(-0.241,0.231,-0.107))-0.109);
    s = min(s,length(p-vec3f(-0.197,0.287,-0.071))-0.081);
    var bank: f32 = 0.057+0.017*cos(p.x*31.0)+0.019*cos(p.x*19.0);
    return min(s,length((p.yz-vec2f(0.073,0.091))*vec2f(1.0,0.61))-bank);
}
// Integrate through rising cloud lobes, probing optical thickness
// toward the sun at two scales. Erosion travels with the updraft.
fn sky(p: vec2f, t: f32) -> vec3f {
    var h: f32 = max(p.y,0.0);
    var c: vec3f = mix(vec3f(0.491,1.671,2.997),vec3f(0.011,0.291,0.797),1.0-exp(-6.11*h));
    var q: vec2f = p+vec2f(0.081+0.019*sin(t),0.0);
    q.y *= 1.421-0.531*uniforms.cloudsHigh;
    var horizon: f32 = 1.0-smoothstep(0.0,0.193,p.y);
    var sun: vec3f = normalize(vec3f(0.831,0.371,0.491));
    var flow: vec3f = vec3f(sin(t)*0.027,cos(t)*0.031,0.041*sin(t+1.17));
    var wisps: vec4f = weather(q*vec2f(153.71,581.13)+flow.xy*313.1);
    c += vec3f(0.317,0.351,0.493)*horizon*smoothstep(0.41,0.713,wisps.z+0.251*wisps.w);
    if (q.y>0.551 || q.y<0.0) { return c; }
    var sum: vec3f = vec3f(0.0);
    var trans: f32 = 1.0;
    var z: f32 = -0.261;
    var mask: f32 = smoothstep(0.011,0.097,q.y);
    for (var j: i32 = 0; j<23; j++) {
        if (trans<0.019 || z>0.311) { break; }
        var v: vec3f = vec3f(q,z);
        var dist: f32 = lobes(v);
        if (dist>0.077) { z += dist-0.063; continue; }
        var local: vec3f = v+flow;
        var billow: f32 = vapor(local*18.91);
        var fluff: f32 = vapor(local*41.33+vec3f(billow));
        var rim: f32 = vapor(local*93.11+vec3f(fluff));
        var edge: f32 = dist-0.091*billow-0.047*fluff-0.027*rim-0.017*(wisps.w-0.51);
        if (edge>0.021) { z += max(0.014,edge*0.49); continue; }
        var opacity: f32 = smoothstep(0.0,0.043,0.017-edge)*mask;
        var thickness: f32 = max(0.0,0.019-lobes(v+0.033*sun)+0.067*vapor((local+0.033*sun)*18.91));
        var deep: f32 = max(0.0,-lobes(v+0.087*sun));
        var micro: f32 = vapor(211.73*local+vec3f(1.7*rim));
        var crest: f32 = smoothstep(-0.021,0.011,edge+0.011*micro);
        var scatter: f32 = 0.71+0.49*fluff+0.391*micro+0.571*rim;
        var through: f32 = exp(-41.0*thickness-23.7*deep);
        var bounce: f32 = sat(0.237+0.731*fluff+0.391*rim+0.53*billow+0.87*(h-0.117));
        var shade: vec3f = mix(vec3f(0.323,0.493,0.771),vec3f(1.07,1.417,1.817),bounce);
        var lit: vec3f = shade*(0.417+0.417*h+0.291*trans)+vec3f(3.17,2.41,1.711)*through*scatter*(0.273+0.839*uniforms.daylight+0.611*bounce);
        var haze: f32 = 1.0-smoothstep(0.047,0.157,p.y);
        lit = mix(lit,vec3f(0.839,1.419,2.517),0.69*haze);
        lit += vec3f(1.291,0.873,0.411)*crest*scatter*sat(0.711+q.x)*smoothstep(0.17,0.417,q.y);
        lit += vec3f(1.031,0.879,0.637)*through*bell((edge-0.007)*103.17);
        sum += lit*opacity*trans;
        trans *= 1.0-opacity;
        z += 0.019;
    }
    return sum+c*trans;
}
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = pixel/384.0-vec2f(1.125,0.0);
    // Pack the outer cloud banks more tightly so a wide lens
    // can look past the central formation without a vertical seam.
    var wing: f32 = max(0.0,abs(p.x)-0.811);
    p.x += (wing/(1.0-2.861*wing)-wing)*(2.0*step(0.0,p.x)-1.0);
    return vec4f(sky(p,tau()),1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
