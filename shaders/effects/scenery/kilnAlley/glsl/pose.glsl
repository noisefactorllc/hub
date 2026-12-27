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
uniform float heat;
uniform float glaze;
uniform float focus;
uniform float motes;
out vec4 fragColor;

vec3 chimney(float id) {
    float z = 12.291+5.17*id;
    return vec3(-2.379+0.191*id,5.631+0.117*z-0.217*id,z);
}
float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

// Store the local frame and the surface key once per solid.
vec4 draw(vec2 pixel) {
    float t = 6.28318530718*fract(time);
    float g = floor(pixel.y/8.0);
    float j = floor(pixel.y)-g*8.0;
    float a = hashCell(ivec2(vec2(g,j)));
    float side = 1.0-4.0*fract(g*0.5);
    float key = a;

    vec3 center = vec3(0.0);
    vec3 direction = vec3(0.0,1.0,0.0);
    vec3 extent = vec3(0.0);
    float yaw = 0.0;
    key = 1.0;
    if (g<6.0) {
        float z = 1.791+g*2.671;
        float h = z*0.117;
        if (j<2.0) {
            center = vec3(1.361+1.011*j,1.419+h,z+1.261);
            if (g==0.0 && j==0.0) { center.x = 2.27; }
            extent = vec3(0.079,1.551,0.091);
        } else if (j<5.0) {
            center = vec3(1.931,h+0.369+0.689*(j-2.0),z);
            extent = vec3(0.471,0.047,1.337);
            if (g==0.0) { center.x = 2.131; extent.x = 0.241; }
            if (g==1.0) { center.z += 0.207; extent.z -= 0.207; }
        } else if (j==5.0) {
            center = vec3(1.71,h+2.839,z);
            direction = vec3(-0.43,1.0,0.0);
            extent = vec3(0.989,0.097,1.361);
            key = 2.0;
        } else if (j==6.0) {
            center = vec3(2.481,h+1.611,z);
            extent = vec3(0.093,1.891,1.337);
        } else {
            center = vec3(1.791,h+0.019,z);
            extent = vec3(0.871,0.319,1.337);
            if (g==0.0) { center.y = 0.3005; center.z += 0.24; extent.z = 1.579; }
            if (g==1.0) { center.z += 0.241; extent.z -= 0.241; }
            key = 3.0;
        }
    } else if (g==6.0) {
        float stackId = floor(j/4.0);
        float stage = j-4.0*stackId;
        vec3 origin = chimney(stackId);
        float z = origin.z;
        float top = origin.y;
        float w = 0.451-0.079*stage;
        center = vec3(origin.x,top-3.307+1.25*stage,z);
        extent = vec3(w,0.629,w);
        if (stage==3.0) {
            center.y = top-0.089;
            extent = vec3(0.399,0.089,0.399);
        }
        key = 3.0;
    } else if (g<11.0) {
        float id = g-7.0;
        float z = 16.819+3.971*id;
        vec3 site = vec3((4.471-0.29*id)*side,0.117*z+0.41+id*0.631,z);
        if (j<2.0) {
            center = site+vec3(0.0,0.911+1.411*j,0.0);
            extent = vec3(2.631-0.411*j,1.411-0.31*j+(1.0-j)*0.451*id,1.871);
            key = 4.0;
        } else if (j<4.0) {
            float dir = 2.0*j-5.0;
            center = site+vec3(dir*1.417,3.311,0.0);
            extent = vec3(1.821,0.149,2.491);
            direction = vec3(dir*0.437,1.0,0.0);
            key = 2.0;
        } else if (j<7.0) {
            center = site+vec3((j-5.0)*1.719,1.491,-1.891);
            extent = vec3(0.071,1.911,0.091);
        } else {
            center = site+vec3(0.0,1.719,0.0);
            extent = vec3(2.491,0.071,2.011);
            key = 2.0;
        }
    } else if (g<16.0) {
        float k = g-11.0;
        float z = 3.481+3.371*k;
        float h = z*0.117;
        key = 5.0;
        if (j==0.0) {
            center = vec3(-1.73,h+1.19,z+1.481);
            direction = vec3(-0.279,1.0,0.0);
            extent = vec3(0.197,1.323,0.139);
        } else if (j==1.0) {
            center = vec3(-1.731,h-0.041,z);
            extent = vec3(0.241,0.239,1.313);
        } else if (j<5.0) {
            center = vec3(-1.493-0.071*(j-2.0),h+0.249+0.119*(j-2.0),z+1.171+0.071*a);
            yaw = (a-0.5)*0.431;
            extent = vec3(0.171,0.061,0.093);
        } else {
            center = vec3(-2.071,h+0.211+0.571*(j-5.0),z+1.411);
            extent = vec3(0.361,0.311,0.191);
        }
    } else if (g<19.0) {
        float id = g-16.0;
        float z = 11.917+4.971*id;
        float h = 3.09+0.117*z+id*0.219;
        if (j==0.0) {
            center = vec3(-4.931,h-0.591,z);
            extent = vec3(2.171,1.041,2.491);
            key = 4.0;
        } else if (j<3.0) {
            float s = j*2.0-3.0;
            center = vec3(-4.931+s*1.331,h+0.477,z);
            extent = vec3(1.611,0.099,2.711);
            direction = vec3(s*0.419,1.0,0.0);
            key = 2.0;
        } else {
            center = vec3(-2.749,h-0.41,z+1.091*(j-5.0));
            extent = vec3(0.081,0.71,0.069);
        }
    } else {
        float z = 28.671;
        float h = 4.91;
        if (j<2.0) {
            center = vec3(-0.531,h+1.811*j,z);
            extent = vec3(3.37-0.71*j,1.119,2.21);
            key = 4.0;
        } else if (j<4.0) {
            float dir = 2.0*j-5.0;
            center = vec3(-0.531+dir*1.81,h+3.11,z);
            extent = vec3(2.191,0.179,2.731);
            direction = vec3(dir*0.441,1.0,0.0);
            key = 2.0;
        } else {
            center = vec3((j-5.5)*1.71,h+1.231,z-2.217);
            extent = vec3(0.091,1.69,0.087);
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
