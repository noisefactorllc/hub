// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    sunrise: f32,
    eruption: f32,
    wind: f32,
    steam: f32,
    frost: f32,
    clarity: f32,
    ripples: f32,
    flurries: f32,
    focus: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn cellIndex(p: vec2f) -> vec2i {
    return vec2i(i32(p.x),i32(p.y));
}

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
    return mix(mix(hashCell(cellIndex(i)),hashCell(cellIndex(i+vec2f(1.0,0.0))),f.x),
               mix(hashCell(cellIndex(i+vec2f(0.0,1.0))),hashCell(cellIndex(i+vec2f(1.0))),f.x),f.y);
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
fn bell(a: f32) -> f32 { return exp(-a*a); }

// Density is cached in horizontal rows of depth slices. Lift the folds
// through a full period while curling a slower octave around the plume.
fn eddy(p: vec3f) -> f32 {
    var b: vec3f = floor(p);
    var f: vec3f = fract(p);
    f = f*f*(vec3f(3.0)-2.0*f);
    var uv: vec2f = b.xy+vec2f(39.0,91.0)*b.z;
    var a: f32 = mix(hashCell(cellIndex(uv)),hashCell(cellIndex(uv+vec2f(1.0,0.0))),f.x);
    var c: f32 = mix(hashCell(cellIndex(uv+vec2f(0.0,1.0))),hashCell(cellIndex(uv+vec2f(1.0))),f.x);
    uv += vec2f(39.0,91.0);
    var d: f32 = mix(hashCell(cellIndex(uv)),hashCell(cellIndex(uv+vec2f(1.0,0.0))),f.x);
    var e: f32 = mix(hashCell(cellIndex(uv+vec2f(0.0,1.0))),hashCell(cellIndex(uv+vec2f(1.0))),f.x);
    return mix(mix(a,c,f.y),mix(d,e,f.y),f.z);
}

fn draw(px: vec2f) -> vec4f {
    var tile: vec2f = floor(px/vec2f(160.0,64.0));
    var uv: vec2f = px-tile*vec2f(160.0,64.0)-vec2f(0.5);
    var z: f32 = 7.0+(tile.x+tile.y*8.0)*0.5;
    var t: f32 = tau();
    var x: f32 = uv.x*0.20-12.0;
    var y: f32 = uv.y*0.145-0.58;
    var axis: vec3f = vec3f(0.47*x,0.57*y,0.51*z)+0.37*vec3f(cos(t),sin(t),cos(t*2.0));
    var fold: f32 = eddy(axis)+0.32*eddy(axis*2.47)-0.66;
    var twist: f32 = eddy(axis.zxy+vec3f(4.61,3.21,1.72))+0.47*eddy(axis*2.41+vec3f(1.07))-0.735;
    var floorY: f32 = y-0.07*(z-8.0);
    var v: f32 = max(0.0,floorY+1.26*fold*smoothstep(0.0,1.1,floorY));
    var shear: f32 = 0.84+0.64*uniforms.wind;
    var u: f32 = x-v*shear+2.97*twist+0.61*fold;
    var h: f32 = 0.79*exp(-0.117*v);
    var mainVent: f32 = 0.0;
    var warped: vec3f = vec3f(x+1.61*twist,v,z+1.13*fold);
    for (var i: i32 = 0; i < 7; i++) {
        var k: f32 = f32(i);
        var level: f32 = 0.42+0.89*k+0.21*sin(2.37*k-2.0*t);
        var core: vec3f = vec3f(-3.71+shear*level+0.49*sin(t-k*1.31),level,22.0+0.77*cos(k*2.16+t));
        var delta: vec3f = (warped-core)/vec3f(1.22+0.19*level,0.83+0.15*level,1.49+0.081*level);
        mainVent += 0.57*(1.0-smoothstep(0.11,1.84,dot(delta,delta)));
    }
    var cauldron: f32 = bell((u-9.22)/(1.48+0.5*v))*bell((z-16.9)/2.04);
    var seeps: f32 = bell((u-2.23)/(1.41+0.24*v))*bell((z-19.7)/1.73);
    var damp: f32 = 0.22*bell((v-0.26)/0.54)*bell((z-13.9)/5.75);
    var weight: f32 = damp+h*(1.89*mainVent+0.28*cauldron*exp(-0.24*v)+0.52*seeps*exp(-0.38*v));
    if (weight < 0.014) { return vec4f(0.0); }
    var p: vec3f = vec3f(0.56*x+0.13*twist,0.68*v,0.68*z);
    var phase: f32 = fract(uniforms.time);
    var a: f32 = eddy(p+vec3f(0.27*sin(t),-3.39*phase,0.19*cos(t)));
    var b: f32 = eddy(p+vec3f(0.27*sin(t),3.39*(1.0-phase),0.19*cos(t)));
    var swirl: f32 = mix(a,b,smoothstep(0.0,1.0,phase));
    p.x += 1.14*(swirl-0.49);
    var drift: vec3f = vec3f(sin(2.0*t),cos(2.0*t),0.42*sin(t));
    var g: f32 = eddy(p*2.08+0.83*drift);
    var billow: f32 = 1.0-abs(2.0*eddy(3.8*p+vec3f(1.32*g)-0.54*drift)-1.0);
    var turbulence: f32 = 0.59*swirl+0.31*g+0.237*billow;
    var rho: f32 = smoothstep(0.525,0.749,turbulence+0.147*weight)*weight;
    rho *= smoothstep(0.01,0.54,floorY)*(1.0-smoothstep(6.32,8.05,y));
    rho *= smoothstep(-11.9,-9.0,x)*(1.0-smoothstep(17.8,19.71,x));
    return vec4f(rho,billow,g,1.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
