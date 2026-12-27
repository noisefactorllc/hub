// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

struct Uniforms {
    resolution: vec2f,
    time: f32,
    travel: f32,
    approach: f32,
    altitude: f32,
    fill: f32,
    pressure: f32,
    lamps: f32,
    weather: f32,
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

// Store the local frame and the surface key once per solid.
fn draw(pixel: vec2f) -> vec4f {
    var t: f32 = 6.28318530718*fract(uniforms.time);
    var g: f32 = floor(pixel.y/9.0);
    var j: f32 = floor(pixel.y)-g*9.0;

    var a: f32 = hashCell(vec2i(vec2f(g,j)));
    var b: f32 = hashCell(vec2i(vec2f(g,j+23.0)));

    var key: f32 = a;

    var center: vec3f = vec3f(0.0);
    var extent: vec3f = vec3f(0.0);
    var direction: vec3f = vec3f(0.0,1.0,0.0);
    var yaw: f32 = 0.0;
    if (g<8.0) {
        var wing: f32 = floor(g/4.0)*2.0-1.0;
        var section: f32 = g-4.0*floor(g/4.0);
        var angle: f32 = 0.213+0.011*uniforms.pressure+0.0017*sin(2.0*t);
        yaw = wing*angle;
        var beam: vec3f = vec3f(wing*cos(angle),0.0,-sin(angle));
        var facing: vec3f = vec3f(sin(yaw),0.0,cos(yaw));
        var latch: vec3f = vec3f(1.041+wing*(0.009+0.021*uniforms.pressure),0.0,11.97);
        var up: vec3f = vec3f(0.0,1.0,0.0);
        if (section<2.0) {
            center = latch+beam*(0.0915+0.183*(j+9.0*section))+up*1.781+facing*(0.021*b);
            extent = vec3f(0.0919,2.391,0.149);
            key = 0.0;
        } else if (section<3.0) {
            if (j<4.0) {
                var depth: f32 = 0.174+0.067*min(2.0,3.0-j);
                center = latch+beam*1.67+up*(0.211+1.311*j)-facing*(depth+0.062);
                extent = vec3f(1.661,0.123,depth);
                key = 1.0;
            } else if (j<7.0) {
                center = latch+beam*(0.107+1.531*(j-4.0))+up*1.791-facing*0.657;
                extent = vec3f(0.089,2.441,0.081);
                key = 2.0;
            } else if (j==7.0) {
                center = latch+beam*1.639+up*2.171-facing*0.523;
                direction = beam*2.991+up*3.671;
                extent = vec3f(0.13,2.413,0.117);
                key = 0.0;
            } else {
                center = latch+beam*4.313+up*4.611;
                extent = vec3f(1.99,0.149,0.171);
                key = 1.0;
            }
        } else {
            if (j<6.0) {
                center = latch+beam*(0.071+0.621*j)+up*4.541;
                extent = vec3f(0.021,0.371,0.021);
            } else if (j<8.0) {
                center = latch+beam*1.631+up*(4.537+0.359*(j-6.0));
                extent = vec3f(1.571,0.017,0.017);
            } else {
                center = latch+beam*3.161+up*4.441;
                extent = vec3f(0.091,0.269,0.191);
            }
            key = 2.0;
        }
    } else if (g==8.0) {
        var y: f32 = 0.819+0.111*j;
        var z: f32 = 4.11+0.519*j;
        if (j==0.0) { z = 0.161; }
        if (j>3.0) { z += 1.791; }
        center = vec3f(-3.303,0.5*y-0.71,z);
        extent = vec3f(1.21,0.5*y+0.71,0.261);
        if (j==0.0) { extent.z = 4.231; }
        if (j==4.0) { center.z -= 0.897; extent.z += 0.897; }
        key = 3.0;
    } else if (g==9.0) {
        if (j==0.0) {
            center = vec3f(-4.887,2.1,4.91);
            extent = vec3f(0.431,3.119,7.71);
        } else if (j==1.0) {
            center = vec3f(4.831,1.534,5.11);
            extent = vec3f(0.571,2.63,7.71);
        } else if (j==2.0) {
            center = vec3f(-3.37,0.411,11.571);
            extent = vec3f(1.211,1.29,1.581);
        } else if (j<5.0) {
            center = vec3f(-2.419+6.951*(j-3.0),1.371,11.791);
            extent = vec3f(0.331,2.941,0.911);
        } else {
            center = vec3f(-3.49,1.649+0.51*(j-5.0),11.932+0.33*(j-5.0));
            extent = vec3f(1.071,0.803,0.471);
        }
        key = 3.0;
    } else if (g==10.0) {
        center = vec3f(-4.207,1.817,0.391+1.49*j);
        extent = vec3f(0.021,0.961,0.021);
        if (j==8.0) {
            direction = vec3f(0.0,0.0,1.0);
            yaw = 1.571;
            center = vec3f(-4.207,2.739,5.67);
            extent = vec3f(0.029,5.791,0.029);
        }
        key = 2.0;
    } else {
        var id: f32 = g-11.0;
        var a0: f32 = 0.071*sin(t*3.0+2.73*id)+0.039*sin(5.0*t+id);
        var hook: vec3f = vec3f(-3.913,4.105-0.387*id,5.918+2.177*id);
        var pole: vec3f = vec3f(sin(a0),cos(a0),0.0);
        var bar: vec3f = vec3f(cos(a0),-sin(a0),0.0);
        var lamp: vec3f = hook-0.379*pole;
        direction = pole;
        key = 2.0;
        if (j==0.0) {
            center = hook+vec3f(-0.261,0.0,0.0);
            extent = vec3f(0.341,0.031,0.033);
            direction = vec3f(0.0,1.0,0.0);
        } else if (j==1.0) {
            center = lamp;
            extent = vec3f(0.139,0.191,0.139);
            key = 4.0;
        } else if (j<6.0) {
            center = lamp+bar*(0.123*(2.0*fract(j*0.5)*2.0-1.0))+vec3f(0.0,0.0,0.123*(2.0*step(4.0,j)-1.0));
            direction = pole+(center-lamp)*0.691;
            extent = vec3f(0.013,0.201,0.013);
        } else if (j==6.0) {
            center = lamp+pole*0.231;
            extent = vec3f(0.193,0.059,0.193);
        } else if (j==7.0) {
            center = lamp-pole*0.211;
            extent = vec3f(0.129,0.023,0.129);
        } else {
            center = lamp+pole*0.311;
            extent = vec3f(0.071,0.071,0.071);
        }
    }

    var axis: vec3f = normalize(direction);
    var right: vec3f = normalize(cross(axis,vec3f(sin(yaw),0.0,cos(yaw))));
    var front: vec3f = cross(right,axis);
    if (pixel.x < 1.0) { return vec4f(center,key); }
    if (pixel.x < 2.0) { return vec4f(right,extent.x); }
    if (pixel.x < 3.0) { return vec4f(axis,extent.y); }
    return vec4f(front,extent.z);
}

@fragment
fn main(@builtin(position) pos: vec4f) -> @location(0) vec4f { return draw(pos.xy); }
