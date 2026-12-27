// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    blossom: f32,
    sunbeams: f32,
    breeze: f32,
    moss: f32,
    petals: f32,
    drift: f32,
    warmth: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;
@group(0) @binding(1) var bedTex: texture_2d<f32>;

fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn clockPhase() -> f32 { return 6.28318530718*fract(uniforms.time); }
fn residue(x: f32, p: f32) -> f32 { return x-p*floor(x/p); }
// Only integral row names come through here. Division followed by
// fract can round a row down by one after the walk wraps.
fn wrap(z: f32) -> f32 { return z-24.0*floor((z+0.5)/24.0); }
@group(0) @binding(2) var<uniform> viewMatrix: mat4x4f;
@group(0) @binding(3) var<uniform> viewTanHalfFov: f32;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
fn rigChanged() -> bool {
    return any(viewMatrix[3].xyz != vec3f(0.0, 0.0, -5.0)) ||
        any(viewMatrix[0].xyz != vec3f(1.0, 0.0, 0.0)) ||
        any(viewMatrix[1].xyz != vec3f(0.0, 1.0, 0.0)) ||
        any(viewMatrix[2].xyz != vec3f(0.0, 0.0, 1.0)) ||
        viewTanHalfFov != 0.5773502691896258;
}

fn rigOrigin(eye: vec3f, right: vec3f, up: vec3f, ahead: vec3f, focusDistance: f32) -> vec3f {
    let offset = -viewMatrix[3].xyz;
    let position = vec3f(dot(viewMatrix[0].xyz, offset), dot(viewMatrix[1].xyz, offset), dot(viewMatrix[2].xyz, offset));
    let shift = right * position.x + up * position.y - ahead * (position.z - 5.0);
    return eye + shift * (focusDistance / 5.0);
}


// Move the origin of the repeating scene, including the geometry caches.
// The camera stays at local z = 0 in the ray and tile passes.
fn vineView() -> f32 {
    if (!rigChanged()) { return 0.0; }
    var displacement: f32 = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    var direction: f32 = length(viewMatrix[2].xyz-vec3f(0.0,0.0,1.0));
    var roll: f32 = length(viewMatrix[0].xyz-vec3f(1.0,0.0,0.0));
    var lens: f32 = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

fn walk() -> f32 {
    if (!rigChanged()) { return 24.0*fract(uniforms.travel); }
    var advance: f32 = rigOrigin(vec3f(0.0),vec3f(1.0,0.0,0.0),vec3f(0.0,1.0,0.0),vec3f(0.0,0.0,1.0),1.5).z;
    return 24.0*fract(uniforms.travel+advance/24.0);
}

fn bendX(z: f32) -> f32 {
    var a: f32 = z*0.2617993878;
    return 1.117*sin(a)-0.351*cos(2.0*a+0.45);
}

fn filterbed(uv: vec2f) -> vec4f {
    var q: vec2f = uv*vec2f(512.0,768.0)-vec2f(0.5);
    var col: f32 = q.x-255.5;
    var wing: f32 = max(0.0,abs(col)-319.5);
    if (wing>0.0) {
        q.x = 255.5+sign(col)*(319.5+2.0*wing/(1.0+sqrt(1.0+0.112*wing)));
    }
    q.x = clamp(q.x,-256.0,766.999);
    var a: vec2i = vec2i(floor(q))+vec2i(256,0);
    var f: vec2f = fract(q);
    var y: i32 = a.y;
    var z: i32 = a.y+1;
    if (y<0) { y=767; }
    if (z>=768) { z=0; }
    var l: vec4f = textureLoad(bedTex,vec2i(a.x,y),0);
    var r: vec4f = textureLoad(bedTex,vec2i(a.x+1,y),0);
    var s: vec4f = textureLoad(bedTex,vec2i(a.x,z),0);
    var t: vec4f = textureLoad(bedTex,vec2i(a.x+1,z),0);
    return mix(mix(l,r,f.x),mix(s,t,f.x),f.y);
}
fn underfoot(xz: vec2f) -> vec4f {
    var st: vec2f = vec2f(xz.x/16.0+0.5,fract(xz.y/24.0));
    return filterbed(st);
}

fn draw(pixel: vec2f) -> vec4f {
    var i: f32 = floor(pixel.y);
    var layer: f32 = floor(i/96.0);
    var j: f32 = i-96.0*layer;
    var rootZ: f32 = floor(walk())+layer;
    var k: f32 = wrap(rootZ);
    var slot: f32 = residue(j*17.0,96.0);
    var r: f32 = hashCell(vec2i(vec2f(k,slot)));
    var a: f32 = hashCell(vec2i(vec2f(k,slot+72.0)));
    var b: f32 = hashCell(vec2i(vec2f(k,slot+196.0)));
    var c: f32 = hashCell(vec2i(vec2f(k,slot+471.0)));
    var z: f32 = rootZ+(j+0.13+0.74*b)/96.0;
    var u: f32 = 0.3333333333*z;
    var center: f32 = mix(bendX(floor(u)*3.0),bendX(floor(u)*3.0+3.0),fract(u));
    var x: f32 = center;
    var y: f32 = 3.189;
    var side: f32 = 1.0-4.0*fract(slot*0.5);
    var kind: f32 = floor(r*5.999);
    var yaw: f32 = (a-0.5)*0.47;
    var phase: f32 = 6.28318530718*c;
    var breezeAt: f32 = 0.017+0.137*uniforms.breeze;
    var bend: f32 = breezeAt*sin(2.0*clockPhase()+phase+0.17*x);
    var h: f32 = (0.59+0.61*a+0.13*c)*(0.43+0.77*uniforms.blossom);
    var w: f32 = h*(0.26+0.093*b);
    if (slot>=48.0 && slot<76.0) {
        var group: f32 = floor((slot-48.0)*0.5);
        var s: f32 = hashCell(vec2i(vec2f(k,group+193.0)));
        x += (group-6.5)*0.329+0.331*(s-0.5)+side*(0.071+0.109*c);
        y += 0.217*(s-0.33);
        h *= 0.791+0.33*s;
        w *= 0.98;
    } else if (slot>=76.0 && slot<90.0) {
        x += side*(2.03+0.49*r);
        y = 1.689+0.061*(c-0.35);
        if (slot>=83.0) { y=3.037; }
        h *= 0.93;
        w *= 0.91;
    } else if (slot>=90.0) {
        x += side*(1.83+0.47*b);
        y = 3.27;
        h = -0.51-0.29*c;
        w = 0.59+0.46*b;
        kind = 6.0+floor(1.999*r);
    } else if (slot<13.0) {
        x += 0.351*(slot-6.0)+0.347*(b-0.5);
        y += 0.13*(c-0.3);
    } else if (slot<19.0) {
        x += side*(2.19+0.19*(r-0.5));
        y = 1.671+0.031*sin(3.14159265*z);
        h *= 0.79;
        w *= 0.63;
    } else {
        kind = 6.0+floor(r*1.999);
        h = 0.52+0.41*c;
        w = 1.417*h;
        if (slot<26.0) {
            x += (slot-22.0)*0.69+0.57*(a-0.5);
            y = 3.51;
            h *= -0.71;
        } else if (slot<30.0) {
            x += side*2.191;
            y = 1.617;
            h *= -0.49;
            w *= 0.77;
        } else {
            var bank: f32 = 1.647+0.73*b;
            if (slot<36.0) {
                kind = 9.0;
                h *= 0.197+0.32*c;
                w = 1.37*h;
                bank = 1.571+0.697*b;
            } else if (slot<42.0) {
                bank = 2.19+2.31*b;
                if (r>0.43) { kind=8.0; }
                h *= 1.31+0.39*r;
                w *= 0.93;
            } else {
                bank = 4.13+1.91*b;
                kind = 8.0;
                h = 1.63+1.49*c;
                w = 1.371+1.11*a;
            }
            x = bendX(z)+side*bank;
            y = underfoot(vec2f(x,z)).x-0.07;
        }
    }
    // Tie each spray into the nearest rafter or side rail. Let the
    // stalk spread out below the timber while its root stays still.
    var tie: f32 = 0.0;
    if (kind<6.0) {
        h = -min(h,y-1.901+1.69*smoothstep(0.97,1.87,abs(x-center)));
        var beam: f32 = 3.197;
        var rail: f32 = 1.09*clamp(floor((x-center)/1.09+0.5),-2.0,2.0);
        if (y<2.0) { beam=1.651; rail=2.193*side; }
        h += y-beam;
        y = beam;
        tie = center+rail-x;
        for (var k2: i32 = 0; k2<4; k2++) {
            var station: f32 = (z+tie*yaw)/3.0;
            var here: f32 = 3.0*floor(station);
            tie = mix(bendX(here),bendX(here+3.0),fract(station))+rail-x;
        }
    }
    // The leafy shoots also start on the timber when seen from above.
    if ((slot>=19.0 && slot<30.0) || slot>=90.0) {
        var growth: f32 = vineView();
        var rail: f32 = 1.09*clamp(floor((x-center)/1.09+0.5),-2.0,2.0);
        var beam: f32 = 3.211;
        if (slot>=26.0 && slot<30.0) { rail = 2.193*side; beam = 1.651; }
        var anchor: f32 = center+rail-x;
        for (var k2: i32 = 0; k2<4; k2++) {
            var station: f32 = (z+anchor*yaw)/3.0;
            var here: f32 = 3.0*floor(station);
            anchor = mix(bendX(here),bendX(here+3.0),fract(station))+rail-x;
        }
        tie = growth*anchor;
        h += 0.411*growth*(y-beam);
        y = mix(y,beam,growth);
    }
    if (pixel.x<1.0) { return vec4f(x,y,z-walk(),kind); }
    if (pixel.x<2.0) { return vec4f(w,h,yaw,bend); }
    return vec4f(0.37+0.87*b,c,tie,phase);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
