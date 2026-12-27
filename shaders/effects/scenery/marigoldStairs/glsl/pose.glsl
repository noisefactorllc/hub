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
uniform float turquoise;
uniform float sunlight;
uniform float focus;
uniform float motes;
out vec4 fragColor;

// Store the local frame and the surface key once per solid.
vec4 draw(vec2 pixel) {
    float g = floor(pixel.y/16.0);
    float j = floor(pixel.y)-g*16.0;
    float key = 1.0;

    vec3 center = vec3(0.0);
    vec3 direction = vec3(0.0,1.0,0.0);
    float yaw = 0.0;
    vec3 extent = vec3(0.0);
    if (g<9.0) {
        float tier = floor(g/3.0);
        float k = g-tier*3.0;
        float z = 16.731+2.141*k;
        float y = 3.211*tier;
        float lane = floor(j/3.0)-1.5;
        float stage = j-3.0*floor(j/3.0);
        center = vec3(lane*2.526,y+0.951,z+0.051);
        extent = vec3(0.091,0.957,0.129);
        if (stage==1.0) {
            center.y = y+0.171;
            extent = vec3(0.247,0.151,0.311);
        } else if (stage==2.0) {
            center.y = y+1.881;
            extent = vec3(0.233,0.18,0.291);
        }
        if (j==12.0) {
            center = vec3(0.0,y+3.111,z+0.911);
            extent = vec3(4.181,0.079,1.501);
        } else if (j==13.0) {
            center = vec3(0.0,y+2.967,z+0.891);
            extent = vec3(3.979,0.057,1.239);
        } else if (j==14.0) {
            center = vec3(0.0,y+3.279,z+0.871);
            extent = vec3(4.031,0.077,1.311);
        } else if (j==15.0) {
            center = vec3(0.0,y+3.701,z-0.391);
            extent = vec3(3.971,0.047,0.061);
        }
    } else if (g<12.0) {
        float tier = g-9.0;
        center = vec3((j-7.5)*0.521,3.531+3.211*tier,16.341);
        extent = vec3(0.047,0.219,0.067);
        if (int(j)%5==0) { extent.x=0.117; }
        key = 3.0;
    } else if (g==12.0) {
        center = vec3(-3.917,2.101,3.127);
        extent = vec3(0.399,1.073,0.399);
        yaw = 0.541;
        if (j==1.0) {
            center = vec3(3.087,0.459,4.931);
            extent = vec3(1.391,0.588,0.711);
            yaw = 0.0;
            key = 4.0;
        } else if (j>1.0) {
            float side = 2.0*floor((j-2.0)/7.0)-1.0;
            float k = float(int(j-2.0)%7);
            yaw = 0.0;
            center = vec3(5.413*side,2.497,3.071+k*1.897);
            extent = vec3(0.137,0.441,0.107);
            if (int(k)%2==1) { extent += vec3(0.033,0.039,0.031); }
            key = 3.0;
        }
    } else if (g==13.0) {
        float level = floor(j/8.0);
        float id = min(5.0,j-8.0*level);
        center = vec3((2.0*level-1.0)*(5.471+floor(id/2.0)*1.191),2.931+floor(id/2.0)*2.691,10.0);
        extent = vec3(0.131,0.081,11.19);
        if (int(j)%2==1) { center.y -= 0.161; extent.x=0.103; }
        if (j-8.0*level>=6.0) {
            center = vec3((2.0*level-1.0)*6.411,6.411+3.211*float(int(j)%2),18.591);
            extent = vec3(2.531,0.117,0.511);
        }
    } else if (g==14.0) {
        center = vec3(-0.881,3.961,4.029);
        yaw = -0.289;
        extent = vec3(4.271,0.131,0.181);
        if (j==1.0) {
            yaw = -0.317;
            center = vec3(2.155,2.101,4.931);
            extent = vec3(0.399,1.073,0.399);
        } else if (j>1.0) {
            float side = 2.0*floor((j-2.0)/7.0)-1.0;
            float k = float(int(j-2.0)%7);
            center = vec3(-0.881+side*(3.036-0.019*k),3.177+0.111*k,4.029+0.902*side);
            extent = vec3(0.311+0.093*k,0.073,0.331);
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
