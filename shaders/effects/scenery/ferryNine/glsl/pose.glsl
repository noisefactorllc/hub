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
uniform float traffic;
uniform float wave;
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




// Tangent and position on the same closed crossing drive the boats
// and the wakes they leave in the shared wave field.
vec4 crossing(float k, float phase) {
    float shift = 0.84*(traffic-0.5);
    float a = phase*(1.0+step(0.5,k))+2.73*k-0.71+shift;
    vec2 radius = vec2(6.82+2.06*k,4.13);
    vec2 root = vec2(-1.2,18.75);
    if (k == 1.0) { root = vec2(-12.4,32.6); }
    if (k == 2.0) { root = vec2(6.1,43.4); }
    vec2 spot = root-radius*vec2(sin(a),cos(a));
    vec2 tangent = normalize(radius*vec2(-cos(a),sin(a)));
    return vec4(spot,tangent);
}

// Store all solids in one basis atlas for camera, reflection and solar rays.
vec4 solid(float x, vec3 p, vec3 u, vec3 v, vec3 halfSize, float key) {
    if (x < 1.0) { return vec4(p,key); }
    if (x < 2.0) { return vec4(u,halfSize.x); }
    if (x < 3.0) { return vec4(v,halfSize.y); }
    return vec4(cross(u,v),halfSize.z);
}
vec3 harbor(vec3 p) {
    return vec3(0.851024*p.x-0.525126*p.z,p.y,15.94+0.525126*p.x+0.851024*p.z);
}
vec4 beam(float x, vec3 a, vec3 b, vec2 section, float key) {
    vec3 c = harbor(a);
    vec3 d = harbor(b);
    vec3 v = normalize(d-c);
    vec3 up = vec3(0.0,1.0,0.0);
    if (abs(v.y) > 0.95) { up = vec3(-0.525126,0.0,0.851024); }
    return solid(x,0.5*(c+d),normalize(cross(v,up)),v,vec3(section.x,0.5*length(d-c)+0.006,section.y),key);
}
float arch(float s) { return 6.03+8.89*(1.0-sq(s/22.4)); }
vec4 draw(vec2 pixel) {
    float t = 6.28318530718*fract(time);
    float g = floor(pixel.y/12.0);
    float j = floor(pixel.y)-g*12.0;
    float x = pixel.x;
    float hand = 1.0-4.0*fract(0.5*j);
    vec3 up = vec3(0.0,1.0,0.0);
    vec3 along = normalize(vec3(0.851024,0.0,0.525126));
    if (g < 16.0) {
        float u = (g-8.0)*2.8;
        float b = u+2.8;
        float z = hand*2.17;
        float h = arch(u);
        float e = arch(b);
        if (j < 1.0) { return solid(x,harbor(vec3(u+1.4,7.21,0.0)),along,up,vec3(1.403,0.129,2.39),0.0); }
        if (j < 2.0) { return beam(x,vec3(u,6.81,-2.35),vec3(u,6.81,2.35),vec2(0.088,0.30),1.0); }
        if (j < 4.0) { return beam(x,vec3(u,h,z),vec3(b,e,z),vec2(0.182,0.17),2.0); }
        if (j < 6.0) { return beam(x,vec3(u,h+1.48,z),vec3(b,e+1.48,z),vec2(0.158,0.149),2.0); }
        if (j < 8.0) { return beam(x,vec3(u,h,z),vec3(b,e+1.48,z),vec2(0.077,0.074),1.0); }
        if (j < 10.0) { return beam(x,vec3(u,min(6.64,h),z),vec3(u,max(h+1.48,7.49),z),vec2(0.08,0.097),1.0); }
        return beam(x,vec3(u,6.85,z),vec3(b,6.85,z),vec2(0.079,0.28),0.5);
    }
    if (g < 24.0) {
        // Row of top cross ties, bottom stringers and diagonal bracing.
        float u = (g-20.0)*5.6+floor(j/6.0)*2.8;
        float r = j-6.0*floor(j/6.0);
        if (r < 2.0) { return beam(x,vec3(u,arch(u)+1.48,hand*2.17),vec3(u+2.8,arch(u+2.8),hand*2.17),vec2(0.069,0.059),1.0); }
        if (r < 4.0) { return beam(x,vec3(u,7.0,hand*0.806),vec3(u+2.8,7.0,hand*0.806),vec2(0.079,0.137),0.5); }
        if (r < 5.0) { return beam(x,vec3(u,arch(u)+1.48,-2.17),vec3(u,arch(u)+1.48,2.17),vec2(0.09,0.093),1.0); }
        return beam(x,vec3(u,6.69,-2.16),vec3(u+2.8,6.69,2.16),vec2(0.057,0.054),1.0);
    }
    if (g < 26.0) {
        float end = (g-24.5)*2.0;
        float u = 22.4*end;
        float z = hand*2.32;
        if (j < 2.0) { return solid(x,harbor(vec3(u,4.45,z)),along,up,vec3(0.94,5.02,0.78),2.5); }
        if (j < 4.0) { return solid(x,harbor(vec3(u,9.68,z)),along,up,vec3(0.836,0.216,0.667),2.6); }
        if (j < 6.0) { return solid(x,harbor(vec3(u,0.64,z)),along,up,vec3(1.31,0.82,1.11),2.5); }
        if (j < 7.0) { return solid(x,harbor(vec3(u+end*34.0,7.02,0.0)),along,up,vec3(34.07,0.26,2.28),0.0); }
        if (j < 8.0) { return beam(x,vec3(u,6.41,-2.57),vec3(u,6.41,2.57),vec2(0.33,0.24),0.5); }
        return solid(x,harbor(vec3(u+end*(7.3+8.9*floor((j-8.0)/2.0)),3.1,z)),along,up,vec3(0.44,3.87,0.43),2.5);
    }
    if (g >= 34.0) {
        float lamp = floor(j/4.0);
        float item = j-lamp*4.0;
        vec3 pier = vec3(-2.11,0.555,3.42)+vec3(-0.633622,0.0,0.773643)*(9.12+5.23*lamp);
        if (item < 1.0) { return solid(x,pier+up*1.16,along,up,vec3(0.038,1.16,0.038),6.0); }
        if (item < 2.0) { return solid(x,pier+up*0.311,along,up,vec3(0.093,0.311,0.093),6.0); }
        if (item < 3.0) { return solid(x,pier+up*2.39,along,up,vec3(0.078,0.097,0.078),7.5); }
        return solid(x,pier+up*2.509,along,up,vec3(0.121,0.034,0.121),6.0);
    }
    if (g >= 32.0) {
        // Cantilevered bones of the near shore abutment.
        float z = (g-32.5)*4.34;
        float u = -14.0;
        if (j < 1.0) { return beam(x,vec3(u,2.31,z),vec3(u+8.4,6.78,z),vec2(0.219,0.349),0.25); }
        if (j < 2.0) { return beam(x,vec3(u,3.16,z),vec3(u+8.4,6.86,z),vec2(0.126,0.095),1.0); }
        float bay = floor((j-2.0)*0.5);
        float a = u+1.4*bay;
        float rise = 2.35+0.745*bay;
        if (hand > 0.0) { return beam(x,vec3(a,rise,z),vec3(a,6.94,z),vec2(0.124,0.11),1.0); }
        return beam(x,vec3(a,6.94,z),vec3(a+1.4,rise+0.745,z),vec2(0.075,0.058),1.0);
    }
    float k = floor((g-26.0)*0.5);
    float item = j+12.0*2.0*fract(g*0.5);
    vec4 route = crossing(k,t);
    vec3 fwd = vec3(route.z,0.0,route.w);
    vec3 side = cross(fwd,up);
    float roll = 0.044*wave*sin(5.0*t+3.2*k);
    up = up*cos(roll)+side*sin(roll);
    vec3 hub = vec3(route.x,0.041+0.079*wave*sin(3.0*t+4.37*k),route.y);
    float scale = 1.0-0.092*k;
    vec3 p = vec3(0.0,0.19,0.0);
    vec3 size = vec3(3.28,0.454,1.06);
    float key = 3.0;
    if (item == 1.0) { p.y = 0.68; size = vec3(3.19,0.061,1.09); key = 5.0; }
    if (item == 2.0) { p.y = 1.013; size = vec3(2.35,0.284,0.879); key = 4.0; }
    if (item == 3.0) { p.y = 1.331; size = vec3(2.87,0.057,1.064); key = 5.0; }
    if (item == 4.0) { p.y = 1.634; size = vec3(1.82,0.254,0.761); key = 4.0; }
    if (item == 5.0) { p.y = 1.907; size = vec3(2.23,0.051,0.947); key = 5.0; }
    if (item == 6.0) { p = vec3(1.19,2.144,0.0); size = vec3(0.54,0.204,0.72); key = 4.5; }
    if (item == 7.0) { p = vec3(1.19,2.396,0.0); size = vec3(0.65,0.052,0.795); key = 6.0; }
    if (item == 8.0) { p = vec3(-0.7,2.17,0.0); size = vec3(0.204,0.27,0.21); key = 6.5; }
    if (item == 9.0) { p = vec3(0.02,2.41,0.0); size = vec3(0.021,0.61,0.021); key = 5.0; }
    if (item == 10.0) { p = vec3(0.02,2.764,0.0); size = vec3(0.019,0.028,0.34); key = 6.0; }
    if (item == 11.0) { p = vec3(0.02,3.045,0.0); size = vec3(0.049,0.046,0.05); key = 7.0; }
    if (item >= 12.0 && item < 20.0) {
        p = vec3(1.72*(floor((item-12.0)*0.5)-1.5),1.015,hand*0.908);
        size = vec3(0.024,0.32,0.024);
        key = 5.0;
    }
    if (item >= 20.0 && item < 22.0) {
        p = vec3(0.0,0.91,hand*1.035);
        size = vec3(2.56,0.027,0.019);
        key = 6.0;
    }
    if (item >= 22.0) {
        p = vec3(1.72,2.21,hand*0.746);
        size = vec3(0.04,0.044,0.04);
        key = 8.5+hand*0.5;
    }
    return solid(x,hub+scale*(p.x*fwd+p.y*up+p.z*cross(fwd,up)),fwd,up,size*scale,key);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
