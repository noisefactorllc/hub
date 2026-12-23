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
// Sun-facing cross section of the sinkhole. Store canopy radiance and
// the open fraction together, so moving gaps cast light into the pool.
fn draw(pixel: vec2f) -> vec4f {
    var p: vec2f = (pixel-vec2f(256.0))/46.0+vec2f(0.391,3.271);
    var inside: f32 = aperture(p);
    if (inside<= -0.071) {
        var outer: vec3f = vec3f(0.036,0.083,0.017)*(0.36+1.31*noise2(p*21.91));
        return vec4f(outer,0.0);
    }
    var q: vec2f = p-vec2f(0.391,3.271);
    var r: f32 = length(q);
    var t: f32 = tau();
    var light: f32 = bell(length((q-vec2f(0.71,0.491))*0.77));
    var c: vec3f = vec3f(0.813,0.947,1.097)*(1.073+0.591*noise2(p*0.61)+1.319*light);
    var trans: f32 = 1.0;
    for (var j: i32 = 0; j<3; j++) {
        var k: f32 = f32(j);
        var v: vec2f = turn(q,1.791+2.073*k);
        v += vec2f(0.073*sin(t+v.y*2.91),0.037*cos(2.0*t+v.x));
        var tree: f32 = noise2(v*1.37+vec2f(9.07*k));
        var edge: f32 = 0.991+0.219*k+0.461*tree+0.23*noise2(4.19*v);
        var density: f32 = smoothstep(edge-0.37,edge+0.39,r+0.119*uniforms.foliage+0.257*noise2(q*3.71));
        density *= smoothstep(0.09,0.44,tree+0.141*noise2(v*3.179));
        var grid: vec2f = vec2f(v.x+v.y*0.41,v.y-v.x*0.13)*(5.71+3.971*k);
        grid += vec2f(1.63*tree,1.83*noise2(v*2.93));
        grid += 0.17*sin(1.721*grid.yx+vec2f(0.719,2.17));
        var id: vec2f = floor(grid);
        var seed: f32 = hashCell(vec2i(id));
        var jitter: vec2f = 0.261*(vec2f(hashCell(vec2i(id+vec2f(13.0,31.0))),seed)-vec2f(0.5));
        var leaf: vec2f = turn(fract(grid)-vec2f(0.5)-jitter,5.31*seed+0.271*cos(t+8.3*seed));
        var vein: f32 = 1.0-smoothstep(0.01,0.11,abs(leaf.y));
        var d: f32 = length(leaf*vec2f(2.17,3.11+2.71*seed))+0.211*abs(leaf.x);
        var part: f32 = smoothstep(0.797,1.213,1.79+0.131*seed-d);
        var mask: f32 = sat(density*(part+0.47*smoothstep(0.21,0.741,noise2(v*19.17)))*(0.77+0.47*uniforms.foliage));
        var tissue: vec3f = mix(vec3f(0.023,0.049,0.009),vec3f(0.269,0.49,0.049),seed*(0.41+0.71*tree));
        c = mix(c,tissue*(0.71+0.39*vein+0.191*k),mask);
        trans *= 1.0-0.91*mask;
    }
    // Dark overhanging boughs and successively finer laterals.
    for (var j: i32 = 0; j<5; j++) {
        var angle: f32 = 1.257*f32(j)-0.391;
        var v: vec2f = turn(q,angle);
        var radius: f32 = 0.032+0.189*smoothstep(1.19,4.33,v.y);
        var x: f32 = v.x-0.241*cos(v.y*2.17+angle)+0.051*sin(9.71*v.y+angle)-0.19*v.y-0.041*sin(t+angle);
        var y: f32 = 0.271+0.611*hashCell(vec2i(vec2f(f32(j),173.0)));
        var endA: f32 = smoothstep(y,y+0.211,v.y);
        var trunk: f32 = 1.0-smoothstep(radius-0.013,radius+0.013,abs(x));
        var branch: f32 = v.y+0.73*abs(x)+0.071*sin(9.13*x+angle)+angle;
        var reach: f32 = 1.0-smoothstep(0.073,0.943,abs(x));
        var twig: f32 = smoothstep(0.91,0.991,cos(branch*14.71+0.47*sin(v.x*23.0)))*reach;
        var leaf: f32 = smoothstep(0.531,0.671,noise2(12.1*v+vec2f(0.14*sin(t),1.31*angle)));
        var cut: f32 = endA*max(trunk,max(twig,leaf*reach));
        trans *= 1.0-cut;
        c = mix(c,mix(vec3f(0.047,0.091,0.011),vec3f(0.009,0.006,0.003),trunk),cut);
    }
    // A few outstretched twigs and leaflets cross the brightest gap.
    var tip: vec2f = q + vec2f(0.067*cos(t+1.1*q.y),0.051*sin(2.0*t));
    var spine: f32 = 0.417 + 0.391*tip.x + 0.063*sin(5.3*tip.x);
    var off: f32 = tip.y - spine;
    var twigMask: f32 = 1.0-smoothstep(0.008,0.033,abs(off));
    var path: f32 = 7.71*tip.x-4.41*abs(off);
    var arc: f32 = sin(3.14159265*fract(path));
    var ellipse: f32 = 1.0-smoothstep(0.711,0.931,abs(off)*3.73+sq(2.0*fract(path)-1.0));
    var foliageMask: f32 = max(twigMask,ellipse*smoothstep(0.13,0.54,arc));
    var masking: f32 = foliageMask*smoothstep(-0.77,0.031,tip.x);
    trans *= 1.0-0.761*masking;
    c = mix(c,vec3f(0.071,0.178,0.013)*(0.75+0.69*arc),masking);
    var opening: f32 = smoothstep(-0.071,0.13,inside);
    var bank: vec3f = vec3f(0.036,0.083,0.017)*(0.36+1.31*noise2(p*21.91));
    return vec4f(mix(bank,c,opening),opening*trans);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
