// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    filaments: f32,
    fluting: f32,
    spread: f32,
    undulation: f32,
    transmission: f32,
    dew: f32,
    veil: f32,
    focus: f32,
    aperture: f32,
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

fn sat(a: f32) -> f32 { return clamp(a,0.0,1.0); }
fn sq(a: f32) -> f32 { return a*a; }

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
// Projected clearing in the near stand. Branch and bark distances are
// evaluated here once for direct visibility and the path to the light.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(480.0,211.0))/24.0;
    var t: f32 = phase();
    var q: f32 = p.x-0.131*p.y-0.133*sin(p.y*0.67);
    var k: f32 = floor((q+0.831)/7.91);
    var seed: f32 = hashCell(vec2i(vec2f(k,31.0)));
    var x: f32 = q-7.91*k-1.371-2.17*seed;
    var grain: f32 = noise2(p*vec2f(6.31,0.91));
    var bark: f32 = fbm(p*vec2f(14.17,1.97)+vec2f(1.431*grain,0.0));
    var width: f32 = 0.591+0.531*seed+0.731*bell(p.y*0.37)-0.017*p.y;
    var trunk: f32 = abs(x)-width+0.179*(bark-0.5);
    var side: f32 = 2.0*step(0.0,x)-1.0;
    var span: f32 = abs(x)-width+0.27;
    var branchY: f32 = p.y-3.73*seed-1.37*side-0.531*span;
    var level: f32 = floor(branchY/3.731);
    var branch: f32 = hashCell(vec2i(vec2f(k+0.3*side,level)));
    var along: f32 = fract(branchY/3.731)*3.731-1.831+0.371*sin(x*2.1+31.1*branch)+0.13*grain;
    var reach: f32 = span/(1.37+1.87*branch);
    var wood: f32 = abs(along)-0.159*sat(1.0-reach);
    var cover: f32 = smoothstep(1.1,5.3,p.y);
    var leaf: f32 = fbm(p*2.317+vec2f(0.123*sin(t+p.y),0.091*cos(2.0*t)));
    var tip: f32 = smoothstep(0.091,0.911,reach);
    var needles: f32 = abs(along)+0.531*grain+1.39*leaf-0.79-tip*0.87;
    var spray: f32 = 1.0-smoothstep(0.77,1.37,reach);
    var hard: f32 = 1.0-smoothstep(-0.041,0.041,trunk);
    var arm: f32 = (1.0-smoothstep(-0.03,0.03,wood))*spray;
    var pad: f32 = (1.0-smoothstep(-0.17,0.19,needles))*spray;
    var twigs: f32 = (1.0-smoothstep(0.031,0.113,abs(along)))*spray;
    pad = min(pad,max(twigs,1.0-smoothstep(0.13,0.531,abs(along))));
    var coverage: f32 = max(hard,max(max(arm,twigs),pad)*cover);
    var sunlit: f32 = sat(-x/max(0.17,width)+1.17*grain-0.713);
    var pigment: vec3f = mix(vec3f(0.037,0.027,0.041),vec3f(0.147,0.097,0.127),bark);
    pigment += vec3f(0.491,0.411,0.131)*sunlit*sq(bark);
    pigment = mix(pigment,vec3f(0.039,0.071,0.009)*(0.471+grain),pad*(1.0-hard));
    return vec4f(pigment*coverage,coverage);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
