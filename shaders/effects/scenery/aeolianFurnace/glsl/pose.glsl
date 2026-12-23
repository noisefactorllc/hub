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
uniform float pitch;
uniform float heat;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

// Store the local frame and the surface key once per solid.
vec4 draw(vec2 pixel) {
    float t = 6.28318530718*fract(time);
    float g = floor(pixel.y/19.0);
    float j = floor(pixel.y)-g*19.0;
    float seed = hashCell(ivec2(vec2(g,17.0)));
    float a = hashCell(ivec2(vec2(g,j)));
    float b = hashCell(ivec2(vec2(g,j+23.0)));
    float c = hashCell(ivec2(vec2(g,j+45.0)));
    float side = 1.0-4.0*fract(g*0.5);
    float key = a;

    // The foundry's first two tripods frame the river. Stagger the far bank.
    float z = 9.6+g*3.86;
    float x = side*(3.9+0.57*seed*z);
    if (g == 0.0) { x = -2.16; z = 8.42; }
    if (g == 1.0) { x = 4.39; z = 15.86; }
    if (g > 1.0) { z = 44.0+seed*13.0; x = (g-7.0)*6.7+2.7*(seed-0.5); }
    float r = 2.24+1.31*seed;
    if (g == 0.0) { r = 3.51; }
    if (g > 1.0) { r *= 0.73; }
    vec3 hub = vec3(x,r*1.38+0.26,z);
    float yaw = 0.06+seed*0.16;
    vec3 direction = vec3(0.0,1.0,0.0);
    vec3 center = hub;
    vec3 extent = r*vec3(1.0,1.0,0.26);
    key = t*(1.0+floor(seed*2.0))+seed*6.28+0.051;
    if (j > 0.0) {
        vec3 top = hub+vec3(0.09,0.0,0.38);
        float k = j-1.0;
        float layer = floor(k/3.0);
        float a0 = 2.0943951*(k-layer*3.0)+0.4;
        float a1 = a0+2.0943951;
        vec3 leg = vec3(0.362*r*cos(a0),-top.y-0.55,0.34*r*sin(a0));
        vec3 nextLeg = vec3(0.362*r*cos(a1),-top.y-0.55,0.34*r*sin(a1));
        vec3 p0 = top+leg;
        vec3 p1 = top;
        float width = 0.062;
        if (layer > 0.0) {
            float sectionT = 0.12+layer*0.132;
            p0 = top+leg*sectionT;
            p1 = top+nextLeg*(sectionT+0.11);
            width = 0.015;
        }
        // Deck and collar under the spindle. The other crossbars stay open.
        if (j == 18.0) {
            p0 = top-vec3(0.0,0.76,0.0);
            p1 = top+vec3(0.0,0.15,0.0);
            width = 0.225;
        }
        center = (p0+p1)*0.5;
        direction = p1-p0;
        extent = vec3(width,length(direction)*0.5+0.038,width);
        key = -1.0;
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
