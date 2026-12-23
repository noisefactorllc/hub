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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float suspension;
uniform float striation;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }

float passage(float z) {
    float a = 0.25*z+6.28318530718*fract(time);
    return 0.611*sin(2.0*a)+0.321*sin(3.0*a+0.713)+0.157*sin(5.0*a-0.617);
}

vec2 shaftBase() {
    return vec2(passage(5.37)+0.923,5.37);
}

// Store the local frame and the surface key once per solid.
vec4 draw(vec2 pixel) {
    float t = 6.28318530718*fract(time);
    float g = floor(pixel.y/7.0);
    float j = floor(pixel.y)-g*7.0;
    float seed = hashCell(ivec2(vec2(g,17.0)));
    float a = hashCell(ivec2(vec2(g,j)));
    float b = hashCell(ivec2(vec2(g,j+23.0)));
    float c = hashCell(ivec2(vec2(g,j+45.0)));
    float side = 1.0-4.0*fract(g*0.5);
    float key = a;

    // Individual laminae flake away where the fault opens.
    float z = -2.0+25.13274123*fract((g+0.89*a)/7.0-fract(time));
    float x = 1.33*sin(0.5*z+2.0*t)+side*(1.01+0.41*b);
    float y = 0.49+c*3.26+(suspension-0.45)*1.6+0.28*sin(t+6.3*a);
    float alive = 1.0;
    float roll = 0.0;
    if (j<5.0) {
        // Tumble down the shaft. The chip disappears into the sand
        // before it cycles back through the high opening.
        float level = fract((g*5.0+j+0.47)/35.0-fract(time));
        alive = smoothstep(0.001,0.089,level)*(1.0-smoothstep(0.889,0.999,level));
        roll = t*side;
        y = 0.37+4.73*level+0.051*sin(2.0*t+71.0*b)+(suspension-0.51)*(0.79+0.21*sin(6.0*a));
        vec2 axisB = shaftBase()+y*vec2(0.197,-0.137);
        x = axisB.x+0.391*(c-0.5)+0.173*sin(3.0*t+18.3*a);
        z = axisB.y+0.511*sin(7.13*a+t)+0.11*sin(t*2.0+17.0*b);
    } else {
        x = passage(z)+0.91*side;
    }
    float yaw = b*5.9+0.43*sin(t+3.4*b)+roll;
    vec3 center = vec3(x,y,z);
    float r = (0.018+0.11*sq(sq(b)))*alive;
    vec3 extent = vec3(r,r*0.107,r*0.57);
    vec3 direction = vec3(a-0.5,1.0,c-0.6)+vec3(0.73*sin(2.0*roll),0.0,0.37*sin(roll));

    extent *= smoothstep(0.0,0.6,z)*(0.012+0.988*(1.0-smoothstep(15.0,23.0,z)));
    vec3 axis = normalize(direction);
    vec3 right = normalize(cross(axis,vec3(sin(yaw),0.0,cos(yaw))));
    vec3 front = cross(right,axis);
    if (pixel.x < 1.0) { return vec4(center,key); }
    if (pixel.x < 2.0) { return vec4(right,extent.x); }
    if (pixel.x < 3.0) { return vec4(axis,extent.y); }
    return vec4(front,extent.z);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
