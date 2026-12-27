// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    flowers: f32,
    breeze: f32,
    sunlight: f32,
    petals: f32,
    wetness: f32,
    lamps: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn season() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn bell(x: f32) -> f32 { return exp(-x*x); }
fn street(z: f32) -> f32 {
    var a: f32 = 6.28318530718 * fract(z / 40.0);
    return 0.78 * sin(a - 0.17) + 0.14 * cos(a * 2.0 + 1.271);
}

@group(0) @binding(1) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(2) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigFov() -> f32 {
    return viewTanHalfFov / 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}

fn rigDirection(ray: vec3f, right: vec3f, up: vec3f, ahead: vec3f) -> vec3f {
    let localRay = vec3f(dot(ray, right), dot(ray, up), -dot(ray, ahead));
    let worldRay = vec3f(dot(viewMatrix[0].xyz, localRay), dot(viewMatrix[1].xyz, localRay), dot(viewMatrix[2].xyz, localRay));
    return right * worldRay.x + up * worldRay.y - ahead * worldRay.z;
}

fn authoredEye() -> vec3f {
    var z: f32 = 40.0*fract(uniforms.travel);
    return vec3f(street(z)-0.711+1.291*(uniforms.approach-0.5),0.974+0.966*uniforms.altitude+0.039*sin(4.0*season()),z);
}
fn camera() -> vec3f {
    if (!rigChanged()) { return authoredEye(); }
    var eye: vec3f = rigOrigin(authoredEye(),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),4.11);
    // Follow the grade below the kerb and clear the balconies on a lateral crane.
    var grade: f32 = 0.201+12.21*smoothstep(5.81,8.31,abs(eye.x));
    var lift: f32 = max(0.0,0.91-abs(eye.y-grade));
    eye.y = max(eye.y,grade)+lift*lift/3.64;
    eye.z = 40.0*fract(eye.z/40.0);
    return eye;
}
// Trace horizontal sections of cast iron in the vertical plane of the ray.
// Each bevel is a cone clipped between the two profile heights.
fn profilePoint(i: i32) -> vec2f {
    if (i==0) { return vec2f(0.143,0.279); }
    if (i==1) { return vec2f(0.217,0.279); }
    if (i==2) { return vec2f(0.239,0.237); }
    if (i==3) { return vec2f(0.343,0.237); }
    if (i==4) { return vec2f(0.372,0.256); }
    if (i==5) { return vec2f(0.391,0.256); }
    if (i==6) { return vec2f(0.441,0.187); }
    if (i==7) { return vec2f(0.897,0.151); }
    if (i==8) { return vec2f(0.931,0.213); }
    if (i==9) { return vec2f(0.967,0.213); }
    if (i==10) { return vec2f(0.992,0.173); }
    if (i==11) { return vec2f(1.039,0.161); }
    if (i==12) { return vec2f(1.067,0.186); }
    if (i==13) { return vec2f(1.121,0.109); }
    if (i==14) { return vec2f(1.311,0.091); }
    return vec2f(1.49,0.08);
}

fn trunk(k: f32, id: f32, signX: f32) -> vec3f {
    var u: f32 = k/4.0;
    var x: f32 = 0.271*sin(k*1.21+id*1.1)*u-signX*(0.193*u+0.37*u*u);
    var y: f32 = 3.371+0.471*hashCell(vec2i(vec2f(id,171.0)));
    return vec3f(x,y*u-0.117,u*0.471*sin(id*31.0+k*0.571));
}
fn bough(k: f32, id: f32, side: f32, v: f32) -> vec3f {
    var seed: f32 = id * 7.3 + k * 1.89;
    var pitch: f32 = 0.22 + 0.30 * hashCell(vec2i(vec2f(k, id + 21.0)));
    var start: vec3f = trunk(3.0 + step(1.5, k), id, side);
    var dir: vec3f = vec3f(0.0);
    if (k < 0.5) { dir = vec3f(-side * 5.25, 2.15, 1.05); }
    else if (k < 1.5) { dir = vec3f(-side * 3.65, 2.38, -3.75); }
    else if (k < 2.5) { dir = vec3f(-side * 3.55, 3.35, 3.65); }
    else if (k < 3.5) { dir = vec3f(side * 1.45, 3.25, -2.65); }
    else { dir = vec3f(side * 1.65, 3.45, 2.75); }
    // A pair of shorter crowns opens a sightline to the ridge.
    if (id>=2.0 && id<4.0 && k<2.71) {
        dir.x *= 0.557;
        dir.y *= 0.861;
    }
    var arch: f32 = sin(v * 3.14159265) * (0.37 + 0.21 * hashCell(vec2i(vec2f(id, k + 9.0))));
    var curl: vec3f = vec3f(
        0.169 * cos(seed + v * 10.81),
        arch + pitch * sin(v * 4.37) + 0.16 * sin(seed) * sin(v * 6.283),
        0.193 * sin(3.01 * seed + v * 8.4)
    );
    curl += vec3f(1.15 * sin(seed * 3.31), 0.78 * sin(seed), 0.68 * cos(seed)) * v;
    // Curl terminal wood up through the blossom masses. Keep the
    // curvature continuous where secondary limbs leave the arch.
    var sweep: f32 = (0.381+0.111*sin(3.37*id))*v*v*v;
    if (k<0.51) { sweep *= 1.951; }
    return start + v * dir + curl * smoothstep(0.0, 0.22, v)+vec3f(0.0,sweep,0.0);
}
fn boughRadius(v: f32, id: f32, k: f32) -> f32 {
    var base: f32 = 0.255 + 0.036 * hashCell(vec2i(vec2f(id, k + 3.0)));
    return base * pow(max(0.0, 1.0 - v), 1.53) + 0.008;
}
fn twig(k: f32, j: f32, id: f32, side: f32, u: f32) -> vec3f {
    var r: f32 = hashCell(vec2i(vec2f(id+3.0*j,11.0+k)));
    var az: f32 = 2.3971*j+1.91*k+id*3.11;
    var v: f32 = min(0.875,0.25+floor(0.5*j)*0.25);
    var start: vec3f = bough(k,id,side,v);
    var dir: vec3f = vec3f(cos(az),0.271+0.611*r,sin(az))*(0.831+1.197*r);
    if (j>5.5) {
        var tip: vec3f = bough(k,id,side,1.0)-start;
        dir = 0.49*dir+1.17*tip+vec3f(0.0,0.19,0.0);
    }
    var wind: f32 = uniforms.breeze*sin(2.0*season()+id*3.17+1.391*k);
    var bend: vec3f = vec3f(0.073*sin(az),0.109+0.051*cos(az),0.078*cos(az));
    var motion: vec3f = vec3f(0.141*wind,0.051*cos(az+season()),0.041*wind);
    return start+(dir+motion)*u+bend*(1.0-abs(u-0.61)*mix(1.0/0.61,1.0/0.39,step(0.61,u)));
}
// Grow the same hierarchy on each side of the seam. Segment endpoints
// are stored relative to the eye to preserve precision at the nearest tree.
fn draw(pixel: vec2f) -> vec4f {
    if (pixel.y>=32.0 && pixel.y<33.0) { return vec4f(profilePoint(i32(pixel.x)),0.0,0.0); }
    var tree: i32 = i32(pixel.y)/2;
    var bend: bool = pixel.y>=33.0;
    if (bend) { tree = i32(pixel.y)-33; }
    var order: i32 = tree%8;
    var id: f32 = f32(order);
    var side: f32 = 2.0*f32(order%2)-1.0;
    var z: f32 = 9.73+10.0*f32(order/2)+side*0.761+1.317*(hashCell(vec2i(vec2f(id,11.0)))-0.5);
    var x: f32 = street(z)+side*(4.811+0.31*hashCell(vec2i(vec2f(id,3.0))));
    var eye: vec3f = camera();
    var dz: f32 = 40.0*fract((z-eye.z+8.0)/40.0)-8.0+40.0*f32(tree/8);
    var root: vec3f = vec3f(x-eye.x,-eye.y,dz);
    var index: i32 = i32(pixel.x);
    var end: f32 = f32(i32(pixel.y)%2);
    if (bend) { end = 0.61; }
    var p: vec3f = vec3f(0.0);
    var size: f32 = 0.0;
    if (index>=90) {
        var g: f32 = f32(index-90);
        var theta: f32 = g*1.04719755+id*1.372;
        var axis: vec3f = vec3f(sin(theta),0.0,cos(theta));
        var f: f32 = hashCell(vec2i(vec2f(g,id+37.0)));
        var buttress: vec3f = trunk(1.0,id,side)+axis*(0.137+0.122*f);
        var toe: vec3f = vec3f(axis.x*0.681,0.0,axis.z*1.101)*(0.681+0.421*f)+vec3f(0.0,0.093,0.0);
        p = mix(buttress,toe,end);
        size = mix(0.244,0.081+0.068*f,end);
    } else if (index < 4) {
        var k: f32 = f32(index)+end;
        p = trunk(k,id,side);
        size = 0.491-0.059*k+0.266*bell(k*1.57);
    } else if (index < 44) {
        var k: f32 = f32((index-4)/8);
        var v: f32 = (f32((index-4)%8)+end)*0.125;
        p = bough(k,id,side,v);
        size = boughRadius(v,id,k);
    } else if (index < 84) {
        var k: f32 = f32((index-44)/8);
        var j: f32 = f32((index-44)%8);
        p = twig(k,j,id,side,end);
        size = (0.057-0.039*floor(j/2.0)/3.0)*(1.0-0.71*end);
        if (end > 0.9) { size = 0.79+0.531*hashCell(vec2i(vec2f(j+id*17.31,k+7.0))); }
    } else {
        var k: f32 = f32((index-84)%5);
        var j: f32 = 2.0*floor(f32(index-84)/5.0);
        var dir: vec3f = vec3f(sin(17.71*k+j),0.391,cos(id*7.19+j));
        p = twig(k,j,id,side,0.61)+dir*(0.971*end);
        size = 0.039;
        if (end > 0.5) { size = 0.611+0.371*hashCell(vec2i(vec2f(id,f32(index)))); }
    }
    if (index>=44 && index<90 && end>0.9) {
        var openSky: f32 = 1.0-smoothstep(0.37,2.731,abs(p.x+x-street(z+p.z)));
        size *= 1.0-0.31*openSky;
    }
    return vec4f(root+p,size);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
