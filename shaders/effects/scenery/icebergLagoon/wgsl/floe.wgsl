// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    drift: f32,
    altitude: f32,
    icebergs: f32,
    glacierBlue: f32,
    ripples: f32,
    twilight: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn turn(p: vec2f, a: f32) -> vec2f {
    return p*cos(a)+vec2f(-p.y,p.x)*sin(a);
}

fn phase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn shore(x: f32) -> f32 {
    var t: f32 = x*0.2617993878;
    return 2.411+0.191*sin(t)+0.139*sin(3.0*t+0.36)+0.085*sin(8.0*t+2.17);
}
fn sandLevel(p: vec2f) -> f32 {
    var dist: f32 = shore(p.x)-p.y;
    return 0.091*dist+0.007*sin(3.14159265*p.x+3.77*p.y)+0.009*cos(5.7595865*p.x-2.71*p.y);
}

// Each slab is the intersection of oblique cuts through a tilted block.
// Cache plane normals and offsets. The near and reflected rays intersect
// the identical solids, including the submerged edges.
fn draw(pixel: vec2f) -> vec4f {
    var j: f32 = floor(pixel.x);
    var index: f32 = floor(pixel.y);
    var g: f32 = floor(index/5.0);
    var member: f32 = index-5.0*g;
    var seed: f32 = hashCell(vec2i(vec2f(g,7.0)));
    var heightSeed: f32 = hashCell(vec2i(vec2f(g,19.0)));
    var x: f32 = 0.544+8.0*g;
    var z: f32 = 8.721+1.06*seed;
    var scale: f32 = 0.651+0.51*uniforms.icebergs;
    var amp: f32 = 0.853+0.44*heightSeed;
    if (g>=3.0) {
        x = 3.17+6.0*(g-3.0);
        z = 12.13+2.73*seed;
        scale *= 0.694+0.161*seed;
        amp *= 1.371;
    }
    if (g>=7.0) {
        x = 3.98*(g-7.0)+1.71*heightSeed;
        z = 17.91+4.46*seed;
        scale *= 0.49;
        amp *= 0.71;
    }
    if (g>=13.0) {
        x = 2.998*(g-13.0)+2.17*seed;
        z = 24.9+11.72*heightSeed;
        scale *= 0.71+seed;
    }
    var t: f32 = phase();
    var shift: f32 = member-2.0;
    var a: f32 = hashCell(vec2i(vec2f(index,2.0)));
    var b: f32 = hashCell(vec2i(vec2f(index,1.0)));
    var c: f32 = hashCell(vec2i(vec2f(index,8.0)));
    var h: f32 = 0.831*amp*mix(0.167,1.056,0.19+0.81*pow(abs(a),1.41));
    h *= 0.869+0.53*cos(1.31*shift+seed*8.73);
    if (g<1.0) { h *= 0.571; }
    if (g==1.0 && member<1.0) { h = h*2.43+0.31; }
    if (g==6.0) { h *= 0.639; }
    if (g==3.0) { h *= 1.391; }
    var tilt: f32 = (seed-0.5)*1.19+0.789*(c-0.5)+0.037*cos(t+g);
    if (g==1.0 && member<1.0) { tilt = -0.471; }
    var yaw: f32 = 0.531*(a-0.5)-0.673*seed;
    var offset: vec2f = turn(vec2f(shift*0.794+(b-0.5)*0.49,(c-0.5)*1.663),-0.443*seed);
    var pos: vec3f = vec3f(x+scale*offset.x+0.191*sin(t+g),0.125*h+0.027*sin(t+7.01*g),z+scale*offset.y+0.23*cos(t+g));
    var radius: vec3f = vec3f(0.579+0.439*b,h,0.581+0.572*c)*scale;
    if (g==1.0 && member<1.0) { radius.z *= 0.613; radius.x *= 0.711; }
    if (g>=21.0) {
        var item: f32 = index-105.0;
        var row: f32 = floor(item/24.0);
        var u: f32 = item-24.0*row+0.729*(a-0.5)+0.137*sin(1.71*item);
        var v: f32 = shore(u)-0.859+0.646*row+(c-0.5)*0.891;
        var size: f32 = 0.046+0.162*b*b;
        if (row>1.5) { size *= 1.55; }
        if (row<0.5) { size *= 0.846; }
        if (row>2.5) {
            var home: f32 = item-72.0;
            var src: f32 = home+105.0+24.0*step(0.34,b);
            var along: f32 = hashCell(vec2i(vec2f(src,2.0)));
            var towards: f32 = hashCell(vec2i(vec2f(src,8.0)));
            var shiftU: f32 = 0.729*(along-0.5)+0.137*sin(1.71*(src-105.0));
            u = home+shiftU+0.212*cos(6.2831853*a);
            v = shore(home+shiftU)-0.859+0.646*step(0.34,b)+(towards-0.5)*0.891+0.157*sin(6.2831853*a);
            size = 0.022+0.067*c;
        }
        var bottom: f32 = sandLevel(vec2f(u,v));
        pos = vec3f(u,max(bottom,-0.045)-(0.013+0.116*abs(c-0.5))*size,v);
        tilt = 1.21*(c-0.5);
        yaw = a*6.28;
        radius = size*vec3f(1.417,0.432+0.519*c,0.683+0.407*a);
    }
    if (g<21.0) {
        radius.x *= 1.09;
        radius.y *= 0.953;
        radius.z *= 1.128;
    }
    if (j<1.0) { return vec4f(pos,length(radius)); }
    var ux: vec3f = vec3f(cos(tilt)*cos(yaw),sin(tilt),cos(tilt)*sin(yaw));
    var uz: vec3f = vec3f(-sin(yaw),0.0,cos(yaw));
    var uy: vec3f = cross(uz,ux);
    if (j<2.0) { return vec4f(ux,radius.x); }
    if (j<3.0) { return vec4f(uy,radius.y); }
    if (j<4.0) { return vec4f(uz,radius.z); }
    var id: vec2f = vec2f(index,j);
    var theta: f32 = j*2.39996+seed*8.0+0.31*hashCell(vec2i(id));
    var dir: vec3f = vec3f(cos(theta),1.96*hashCell(vec2i(id+vec2f(7.0)))-0.98,sin(theta));
    var bias: f32 = 0.812+0.231*hashCell(vec2i(id+vec2f(33.0)));
    if (g==5.0 && j>9.5) {
        // Diagonal bedding breaks the shoulders of the tall paired floes.
        var side: f32 = sign(j-11.42);
        dir = vec3f(side*(0.62+0.35*a),1.0,0.51*sign(j-10.49));
        bias = 0.788+0.058*b;
    }
    if (g>=21.0) { bias *= 0.697+0.334*hashCell(vec2i(id+vec2f(11.0))); }
    var nrm: vec3f = normalize(dir)/radius;
    return vec4f((nrm.x*ux+nrm.y*uy+nrm.z*uz)/length(nrm),bias/length(nrm));
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
