// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    rift: f32,
    sunHeight: f32,
    dust: f32,
    wind: f32,
    ash: f32,
    unfold: f32,
    upheaval: f32,
    particles: f32,
    focus: f32,
    aperture: f32,
}
@group(0) @binding(0) var<uniform> uniforms: Uniforms;


// Integer avalanche keeps the same masonry and rock field on both backends.
fn hashCell(p: vec2i) -> f32 {
    var h: u32 = (u32(p.x)*1597334677u) ^ (u32(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return f32(h ^ (h >> 16u)) * 2.32830643654e-10;
}

fn spin(p: vec2f, a: f32) -> vec2f {
    return vec2f(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

// Store the inverse basis and half extents of each solid once per frame.
// Both the camera and the sun trace exactly the same moving architecture.
fn block(column: i32, center: vec3f, halfSize: vec3f, yaw: f32, roll: f32, rake: f32, circuit: f32) -> vec4f {
    var c: f32 = cos(yaw);
    var s: f32 = sin(yaw);
    var a: f32 = cos(roll);
    var b: f32 = sin(roll);
    if (column == 0) { return vec4f(center,circuit); }
    if (column == 1) { return vec4f(a*c,b-rake,a*s,halfSize.x); }
    if (column == 2) { return vec4f(-b*c,a,-b*s,halfSize.y); }
    return vec4f(-s,0.0,c,halfSize.z);
}

fn draw(pixel: vec2f) -> vec4f {
    var col: i32 = i32(pixel.x);
    var row: i32 = i32(pixel.y);
    var groupId: i32 = row/10;
    var item: i32 = row-groupId*10;
    var phase: f32 = 6.28318530718*fract(uniforms.time);
    if (groupId < 5) {
        var i: i32 = groupId;
        var j: i32 = item;
        if (groupId == 1 && j >= 5) { j += 1; }
        if (groupId >= 2) {
            i = 2+(groupId-2)*3+item/3;
            j = (item%3)*2;
        }
        var k: f32 = f32(i);
        var site: vec2f = vec2f((hashCell(vec2i(vec2f(k,3.0)))-0.5)*109.0,49.0+k*6.0);
        var h: f32 = 5.0+21.0*hashCell(vec2i(vec2f(k,7.0)));
        var angle: f32 = -0.36+0.5*hashCell(vec2i(vec2f(k,8.0)));
        var lean: f32 = 0.17*(hashCell(vec2i(vec2f(k,6.0)))-0.5);
        if (i == 0) { site = vec2f(-6.4,20.0); h = 12.1; angle = -0.43; lean = 0.115; }
        if (i == 1) { site = vec2f(15.8,35.0); h = 11.9; angle = -0.24; lean = -0.19; }
        if (i == 2) { site = vec2f(-23.0,34.0); h = 9.6; lean = 0.26; }
        if (i == 3) { site = vec2f(4.0,49.0); h = 6.8; }
        var gap: f32 = 0.012+0.083*uniforms.rift;
        // Local offsets, half widths and unequal crowns form a broken gate.
        var spec: vec3f = vec3f(-0.068,0.068,1.0);
        var depth: f32 = 0.102;
        var z: f32 = 0.0;
        if (j == 1) { spec = vec3f(gap+0.036,0.036,0.91); }
        if (j == 2) { spec = vec3f(-0.161,0.024,0.77); depth = 0.071; }
        if (j == 3) { spec = vec3f(-0.106,0.016,0.64); z = -0.101; depth = 0.018; }
        if (j == 4) { spec = vec3f(0.0,0.205,0.14); depth = 0.15; }
        if (j == 5) { spec = vec3f(-0.066,0.002,1.059); depth = 0.003; }
        if (j == 6) { spec = vec3f(-0.22,0.073,0.075); depth = 0.17; }
        if (j == 7) { spec = vec3f(0.19,0.104,0.052); depth = 0.18; }
        if (j == 8) { spec = vec3f(-0.093,0.0012,1.025); depth = 0.002; }
        if (j == 9) { spec = vec3f(-0.044,0.0008,1.086); depth = 0.001; }
        if (i == 1) {
            if (j == 0) { spec = vec3f(-0.12,0.12,0.79); }
            if (j == 1) { spec = vec3f(gap+0.018,0.018,1.16); depth = 0.055; }
            if (j == 2) { spec = vec3f(-0.253,0.012,0.49); }
            if (j == 3) { spec = vec3f(-0.082,0.08,0.84); z = 0.06; }
        }
        var delta: vec2f = h*vec2f(cos(angle)*spec.x-sin(angle)*z,sin(angle)*spec.x+cos(angle)*z);
        var y: f32 = 0.5*h*spec.z-1.0;
        delta += vec2f(cos(angle),sin(angle))*lean*y;
        var circuit: f32 = 0.0;
        if (row == 0) { circuit = -1.0; }
        return block(col,vec3f(site.x+delta.x,y,site.y+delta.y),vec3f(h*spec.y,y+2.0,h*depth),angle,0.0,lean,circuit);
    }
    if (groupId < 10) {
        // Counter-rotating broken rings and a plinth.
        var k: f32 = f32((groupId-5)*10+item);
        if (groupId == 9 && item == 6) {
            return block(col,vec3f(-33.0,0.3,25.0),vec3f(3.5,0.63,1.2),-0.47+0.44*sin(phase),0.0,0.0,0.0);
        }
        if (groupId >= 8) { k = 28.0+f32((groupId-8)*7+item); }
        if (k >= 30.0) { k += 2.0; }
        if (k >= 41.0) { k += 1.0; }
        var hub: vec3f = vec3f(-33.0,7.3+0.7*sin(phase),25.0);
        var yaw: f32 = -0.47+0.44*sin(phase);
        var seed: f32 = hashCell(vec2i(vec2f(k,81.0)));
        var a: f32 = k*0.224399475+phase;
        var spread: f32 = smoothstep(0.38,0.99,sin(3.0*a-2.0*phase));
        var radius: f32 = 5.15+uniforms.unfold*spread*(0.55+seed*1.8);
        var size: vec3f = vec3f(0.53,0.75+0.43*seed,0.84+0.42*seed);
        var z: f32 = 0.42*sin(2.0*a+phase);
        if (k >= 28.0) {
            a = (k-28.0)*0.392699082-phase;
            radius = 3.42+0.18*sin(3.0*a+phase);
            size = vec3f(0.61,0.16,0.33);
            z = -0.8+0.65*sin(phase+a*2.0);
        }
        var xy: vec2f = spin(vec2f(0.0,radius),a);
        var xz: vec2f = spin(vec2f(xy.x,z),yaw);
        return block(col,hub+vec3f(xz.x,xy.y,xz.y),size,yaw,a,0.0,0.075);
    }
    if (groupId < 12) {
        if (row == 100) {
            return block(col,vec3f(32.0,1.4,26.0),vec3f(0.44,3.3,0.52),0.4,0.0,0.0,0.0);
        }
        var k: f32 = f32((groupId-10)*7+item-1);
        var f: f32 = k/12.0;
        var lift: f32 = uniforms.unfold*(0.5+0.5*sin(2.0*phase-f*4.5));
        var y: f32 = 5.45+0.46*k+lift*(1.3+3.2*f);
        var width: f32 = 0.46+5.45*f*f;
        var angle: f32 = 0.28+0.43*sin(phase+f*2.5)+lift*0.64;
        return block(col,vec3f(32.0,y,26.0),vec3f(width,0.20,width*0.69),angle,0.0,0.0,0.038);
    }
    if (groupId == 12) {
        var a: f32 = f32(item)*0.6981317+phase;
        var p: vec3f = vec3f(32.0+6.8*cos(a),6.5+3.9*sin(2.0*a+phase),26.0+5.0*sin(a));
        return block(col,p,vec3f(0.115,0.64+0.46*cos(3.0*a),0.19),a,0.39*sin(a+phase),0.0,0.09);
    }
    var bank: i32 = groupId-13;
    var root: vec3f = vec3f(11.6,0.0,15.0);
    var size: f32 = 1.0;
    if (bank == 1) { root = vec3f(-19.5,0.0,13.0); size = 0.73; }
    if (bank == 2) { root = vec3f(46.0,0.0,41.0); size = 2.35; }
    var k: f32 = f32(item);
    var wave: f32 = sin(phase*2.0-k*0.57+f32(bank)*2.1);
    var h: f32 = size*(2.1+0.49*k+uniforms.unfold*(1.2+1.2*wave));
    var tilt: f32 = 0.78-0.165*k+0.29*wave*uniforms.unfold;
    var foot: vec3f = root+size*vec3f((k-4.0)*0.68,-0.5,k*0.54);
    var mid: vec2f = spin(vec2f(0.0,h*0.5),tilt);
    return block(col,foot+vec3f(mid,0.0),vec3f(0.13*size,h*0.53,0.48*size),-0.2,tilt,0.0,0.0);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
