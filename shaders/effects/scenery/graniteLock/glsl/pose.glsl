#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float fill;
uniform float pressure;
uniform float lamps;
uniform float weather;
uniform float focus;
uniform float motes;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Store the local frame and the surface key once per solid.
vec4 draw(vec2 pixel) {
    float t = 6.28318530718*fract(time);
    float g = floor(pixel.y/9.0);
    float j = floor(pixel.y)-g*9.0;

    float a = hashCell(ivec2(vec2(g,j)));
    float b = hashCell(ivec2(vec2(g,j+23.0)));

    float key = a;

    vec3 center = vec3(0.0);
    vec3 extent = vec3(0.0);
    vec3 direction = vec3(0.0,1.0,0.0);
    float yaw = 0.0;
    if (g<8.0) {
        float wing = floor(g/4.0)*2.0-1.0;
        float section = g-4.0*floor(g/4.0);
        float angle = 0.213+0.011*pressure+0.0017*sin(2.0*t);
        yaw = wing*angle;
        vec3 beam = vec3(wing*cos(angle),0.0,-sin(angle));
        vec3 facing = vec3(sin(yaw),0.0,cos(yaw));
        vec3 latch = vec3(1.041+wing*(0.009+0.021*pressure),0.0,11.97);
        vec3 up = vec3(0.0,1.0,0.0);
        if (section<2.0) {
            center = latch+beam*(0.0915+0.183*(j+9.0*section))+up*1.781+facing*(0.021*b);
            extent = vec3(0.0919,2.391,0.149);
            key = 0.0;
        } else if (section<3.0) {
            if (j<4.0) {
                float depth = 0.174+0.067*min(2.0,3.0-j);
                center = latch+beam*1.67+up*(0.211+1.311*j)-facing*(depth+0.062);
                extent = vec3(1.661,0.123,depth);
                key = 1.0;
            } else if (j<7.0) {
                center = latch+beam*(0.107+1.531*(j-4.0))+up*1.791-facing*0.657;
                extent = vec3(0.089,2.441,0.081);
                key = 2.0;
            } else if (j==7.0) {
                center = latch+beam*1.639+up*2.171-facing*0.523;
                direction = beam*2.991+up*3.671;
                extent = vec3(0.13,2.413,0.117);
                key = 0.0;
            } else {
                center = latch+beam*4.313+up*4.611;
                extent = vec3(1.99,0.149,0.171);
                key = 1.0;
            }
        } else {
            if (j<6.0) {
                center = latch+beam*(0.071+0.621*j)+up*4.541;
                extent = vec3(0.021,0.371,0.021);
            } else if (j<8.0) {
                center = latch+beam*1.631+up*(4.537+0.359*(j-6.0));
                extent = vec3(1.571,0.017,0.017);
            } else {
                center = latch+beam*3.161+up*4.441;
                extent = vec3(0.091,0.269,0.191);
            }
            key = 2.0;
        }
    } else if (g==8.0) {
        float y = 0.819+0.111*j;
        float z = 4.11+0.519*j;
        if (j==0.0) { z = 0.161; }
        if (j>3.0) { z += 1.791; }
        center = vec3(-3.303,0.5*y-0.71,z);
        extent = vec3(1.21,0.5*y+0.71,0.261);
        if (j==0.0) { extent.z = 4.231; }
        if (j==4.0) { center.z -= 0.897; extent.z += 0.897; }
        key = 3.0;
    } else if (g==9.0) {
        if (j==0.0) {
            center = vec3(-4.887,2.1,4.91);
            extent = vec3(0.431,3.119,7.71);
        } else if (j==1.0) {
            center = vec3(4.831,1.534,5.11);
            extent = vec3(0.571,2.63,7.71);
        } else if (j==2.0) {
            center = vec3(-3.37,0.411,11.571);
            extent = vec3(1.211,1.29,1.581);
        } else if (j<5.0) {
            center = vec3(-2.419+6.951*(j-3.0),1.371,11.791);
            extent = vec3(0.331,2.941,0.911);
        } else {
            center = vec3(-3.49,1.649+0.51*(j-5.0),11.932+0.33*(j-5.0));
            extent = vec3(1.071,0.803,0.471);
        }
        key = 3.0;
    } else if (g==10.0) {
        center = vec3(-4.207,1.817,0.391+1.49*j);
        extent = vec3(0.021,0.961,0.021);
        if (j==8.0) {
            direction = vec3(0.0,0.0,1.0);
            yaw = 1.571;
            center = vec3(-4.207,2.739,5.67);
            extent = vec3(0.029,5.791,0.029);
        }
        key = 2.0;
    } else {
        float id = g-11.0;
        float a0 = 0.071*sin(t*3.0+2.73*id)+0.039*sin(5.0*t+id);
        vec3 hook = vec3(-3.913,4.105-0.387*id,5.918+2.177*id);
        vec3 pole = vec3(sin(a0),cos(a0),0.0);
        vec3 bar = vec3(cos(a0),-sin(a0),0.0);
        vec3 lamp = hook-0.379*pole;
        direction = pole;
        key = 2.0;
        if (j==0.0) {
            center = hook+vec3(-0.261,0.0,0.0);
            extent = vec3(0.341,0.031,0.033);
            direction = vec3(0.0,1.0,0.0);
        } else if (j==1.0) {
            center = lamp;
            extent = vec3(0.139,0.191,0.139);
            key = 4.0;
        } else if (j<6.0) {
            center = lamp+bar*(0.123*(2.0*fract(j*0.5)*2.0-1.0))+vec3(0.0,0.0,0.123*(2.0*step(4.0,j)-1.0));
            direction = pole+(center-lamp)*0.691;
            extent = vec3(0.013,0.201,0.013);
        } else if (j==6.0) {
            center = lamp+pole*0.231;
            extent = vec3(0.193,0.059,0.193);
        } else if (j==7.0) {
            center = lamp-pole*0.211;
            extent = vec3(0.129,0.023,0.129);
        } else {
            center = lamp+pole*0.311;
            extent = vec3(0.071,0.071,0.071);
        }
    }

    vec3 axis = normalize(direction);
    vec3 right = normalize(cross(axis,vec3(sin(yaw),0.0,cos(yaw))));
    vec3 front = cross(right,axis);
    if (pixel.x < 1.0) { return vec4(center,key); }
    if (pixel.x < 2.0) { return vec4(right,extent.x); }
    if (pixel.x < 3.0) { return vec4(axis,extent.y); }
    return vec4(front,extent.z);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
