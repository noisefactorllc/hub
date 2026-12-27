// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    foliage: f32,
    daylight: f32,
    steam: f32,
    ripple: f32,
    focus: f32,
    motes: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn sq(a: f32) -> f32 { return a*a; }

fn season() -> f32 { return 6.28318530718*fract(uniforms.time); }

fn bole(u: f32) -> vec3f {
    var a: f32 = u*6.91;
    return vec3f(2.87-3.211*sq(u)+0.231*sin(a),-0.31+6.61*u+0.29*sin(a*1.71),9.671-1.913*u+0.39*cos(a*0.87));
}
fn branch(k: i32, t: f32, u: f32) -> vec4f {
    var id: f32 = f32(k/8);
    var a: f32 = hashCell(vec2i(vec2f(id,1.13)));
    var b: f32 = hashCell(vec2i(vec2f(id,3.31)));
    var r: f32 = 0.079+0.543*(1.0-u);
    var p: vec3f = bole(u);
    if (id>0.0) {
        var phi: f32 = 2.399*id+0.711;
        var start: f32 = 0.37+0.521*b;
        if (id<5.0) { start = 0.071; }
        var root: vec3f = bole(start);
        var depth: f32 = (1.77+2.13*a)*u;
        var dir: vec2f = vec2f(sin(phi),cos(phi));
        var d: vec2f = depth*dir+vec2f(dir.y,-dir.x)*(sin(9.71*u+id)-sin(id))*0.171;
        var y: f32 = 1.91*sq(u)+0.219*sin(13.19*u+id)*u;
        if (id<5.0) { y = -0.437*u+0.13*sin(4.71*u); d *= 0.51; }
        if (id==9.0) { d = vec2f(-2.711*u,-1.691*u); y = 0.27*sin(u*7.0)+1.411*u; }
        p = root+vec3f(d.x,y,d.y);
        r = 0.023+(0.127+0.161*a)*sq(1.0-u);
    }
    if (id>=20.0) {
        var z: f32 = 1.611+3.71*floor((id-20.0)*0.31);
        var x: f32 = 5.911*(a-0.5);
        var roof: f32 = 3.551+3.281*sqrt(max(0.0,1.0-sq(x/3.281)));
        var len: f32 = 1.73+3.319*b;
        var sway: f32 = 0.11*sin(t+id+u*1.17)*u+0.013*sin(9.71*u);
        p = vec3f(x+sway,roof+0.071-u*len,z+0.051*sin(5.0*u+id)*u);
        r = (0.051+0.067*b)*(1.07-0.71*u);
    }
    return vec4f(p,r);
}
// A second palm leans out over the flooded basin below the rear vault.
fn palmBole(u: f32) -> vec3f {
    return vec3f(2.697-1.91*sq(u)+0.123*sin(9.1*u),
                -0.21+5.61*u+0.117*sin(12.7*u),
                -7.579+1.76*u+0.19*cos(7.3*u));
}
fn rearBranch(k: i32, t: f32, u: f32) -> vec4f {
    var id: f32 = f32(k/8);
    if (id<1.0) { return vec4f(palmBole(u),0.081+0.387*sq(1.0-u)); }
    var a: f32 = hashCell(vec2i(vec2f(113.0,id)));
    var b: f32 = hashCell(vec2i(vec2f(124.0,id)));
    if (id>=10.0) {
        var side: f32 = 2.0*f32((k/8)%2)-1.0;
        var x: f32 = side*(0.97+1.86*a);
        var z: f32 = -1.211-1.81*floor((id-10.0)*0.5)+0.35*(b-0.5);
        var roof: f32 = 3.551+3.281*sqrt(max(0.0,1.0-sq(x/3.281)));
        var len: f32 = 1.37+2.31*b;
        var sway: f32 = 0.153*sin(t+id+u)*u+0.031*sin(8.7*u);
        var p: vec3f = vec3f(x+sway,roof+0.061-u*len,z+0.111*sin(5.1*u+id)*u);
        return vec4f(p,(0.061+0.057*b)*(1.07-0.73*u));
    }
    var h: f32 = 0.431+0.33*a;
    if (id<4.0) { h = 0.079; }
    var f: f32 = floor(h*8.0)*0.125;
    var root: vec3f = mix(palmBole(f),palmBole(f+0.125),fract(h*8.0));
    var phi: f32 = id*2.399+1.71;
    var tip: vec3f = vec3f(1.57*cos(phi),4.17+1.34*b,-6.35+2.06*sin(phi));
    if (id<4.0) { tip = vec3f(1.971+0.711*sin(phi),-0.18,-7.511+1.317*cos(phi)); }
    var curl: vec3f = vec3f(0.139*sin(phi+u*7.31),0.35*cos(phi+u*3.0),0.15*sin(phi+5.1*u));
    var p: vec3f = mix(root,tip,u)+4.0*u*(1.0-u)*curl;
    var r: f32 = 0.023+(0.137+0.131*a)*sq(1.0-u);
    return vec4f(p,r);
}

// Arched rachis. Each rosette unfurls independently in a patch of wall or masonry.
fn draw(pixel: vec2f) -> vec4f {
    var k: i32 = i32(pixel.x);
    var id: f32 = floor(pixel.y/2.0);
    if (id>=22.0) {
        var index: i32 = i32(id-22.0)*80+k;
        return rearBranch(index,season(),(f32(k%8)+floor(pixel.y-2.0*id))*0.125);
    }
    if (id>=12.0 && id<16.0) {
        var index: i32 = i32(id-12.0)*80+k;
        return branch(index,season(),(f32(k%8)+floor(pixel.y-2.0*id))*0.125);
    }
    var j: f32 = id*80.0+f32(k);
    var g: f32 = floor(j/10.0);
    var h: f32 = floor(g*0.5);
    var side: f32 = f32(i32(g)%2)*2.0-1.0;
    var s: f32 = hashCell(vec2i(vec2f(g,39.0)));
    var v: f32 = hashCell(vec2i(vec2f(g,31.0)));
    var a: f32 = hashCell(vec2i(vec2f(j,41.0)));
    var b: f32 = hashCell(vec2i(vec2f(j,91.0)));
    var c: f32 = hashCell(vec2i(vec2f(j,51.0)));
    var u: f32 = hashCell(vec2i(vec2f(g,61.0)));
    var t: f32 = season();
    var z: f32 = 0.84+h*0.459+0.37*s;
    var y: f32 = 0.211;
    var x: f32 = 2.937;
    var extent: f32 = 0.253+0.221*u;
    if (v>0.37) { y = 0.937; x = 3.011; }
    if (i32(h)%5==1) { extent *= 1.91; }
    if (i32(h)%7==4) { y = 3.41; x = 3.169; }
    if (h==3.0 && side<0.0) { y = 0.93; x = 3.091; z = 3.17; extent = 0.54; }
    var az: f32 = 2.399*j+0.071*sin(t+g*1.31);
    var len: f32 = extent*(0.67+0.491*a)*(0.81+0.37*uniforms.foliage);
    var base: vec3f = vec3f(side*x,y-0.031,z);
    if (side<0.0 && h<3.0) {
        base = vec3f(-3.017,0.197+0.131*h,0.781+0.417*h);
        len *= 0.939;
    }
    if (side<0.0 && h==3.0) {
        base = vec3f(-3.031,0.919,2.811);
        len = 0.411+0.63*a;
        if (j<64.0) { az = 0.057+0.379*(j-60.0)+0.071*cos(t); len += 0.119; }
    }
    if (h>=40.0 && h<48.0) {
        var u0: f32 = 0.219+0.571*s;
        var v0: f32 = floor(u0*8.0)*0.125;
        base = mix(bole(v0),bole(v0+0.125),fract(8.0*u0));
        len = (0.371+0.71*a)*(0.731+0.37*uniforms.foliage);
    }
    if (h>=36.0 && h<40.0) {
        base = vec3f(2.931*side,0.171,0.49+0.57*(h-36.0));
        len = 0.17+0.33*a;
    }
    if (id>=16.0) {
        var bank: f32 = h-64.0;
        var depth: f32 = -0.281-0.573*bank-0.21*s;
        base = vec3f(side*min(x+0.062,3.19),y-0.031,depth);
        az = 1.73+2.399*j+0.071*sin(t+g*1.31);
        len = extent*(0.67+0.491*a)*(0.81+0.37*uniforms.foliage);
        if (bank<16.0) {
            az = 1.433*sin(az)+3.14159265*step(0.0,side);
            len = min(len,0.83*(depth+9.512));
        } else {
            var tuft: i32 = i32(g)-160;
            var limb: i32 = 11+tuft;
            var reach: f32 = 0.69+0.251*s;
            if (tuft>=8) {
                limb = 4+(tuft-8)%6;
                reach = 0.48+0.497*s;
            }
            var joint: f32 = floor(8.0*reach);
            var index: i32 = limb*8;
            var anchor: vec3f = rearBranch(index,t,joint*0.125).xyz;
            var tip: vec3f = rearBranch(index,t,(joint+1.0)*0.125).xyz;
            base = mix(anchor,tip,fract(8.0*reach));
            len = (0.319+0.571*a)*(0.731+0.37*uniforms.foliage);
            if (tuft<8) { len *= 0.69; }
            y = base.y;
        }
    }
    if (pixel.y-2.0*id<1.0) { return vec4f(base,len); }
    var rise: f32 = 1.071+1.679*b+0.17*sin(az+2.0*t);
    var droop: f32 = 1.73+0.571*c;
    if (y<0.5) { droop = min(droop,rise+0.271); }
    if (id>=16.0) {
        var edge: f32 = min(3.16,abs(base.x+len*cos(az)));
        var cap: f32 = 3.551+3.281*sqrt(max(0.0,1.0-sq(edge/3.281)));
        var height: f32 = 0.25*rise*rise/max(0.01,droop)+0.061;
        len = min(len,max(0.071,(cap-base.y-0.031)/height));
    }
    return vec4f(cos(az),sin(az),rise,droop);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
