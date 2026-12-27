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
uniform float draft;
uniform float flame;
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
float ridge(float d, float w) { return exp(-sq(d/w)); }
float flank(float x) { return mix(-1.0,1.0,step(0.0,x)); }
vec3 safeUnit(vec3 p) { return p*inversesqrt(max(1.0e-12,dot(p,p))); }

// Each row describes an arch in world space. Its horizontal velocity
// is constant and the vertical component bends under the grain weight.
vec4 draw(vec2 pixel) {
    int i = int(pixel.y);
    int j = i;
    if (i>=12 && i<24) { j = i-12; }
    float f = float(j);
    float t = 6.28318530718*fract(time);
    float a = hashCell(ivec2(vec2(f,28.0)));
    float b = hashCell(ivec2(vec2(f,61.0)));
    float c = hashCell(ivec2(vec2(f,93.0)));
    float k = hashCell(ivec2(vec2(f,71.0)));
    float wind = 0.061*sin(t+1.4*k)+0.017*cos(3.0*t+5.3*b);
    float x = -1.881+0.902*(a-0.5);
    float z = 1.767+0.61*b;
    float h = 0.79+1.337*c;
    float span = 1.179*(k-0.417);
    float sag = 0.673+1.353*a;
    if (j>=24 && j<29) {
        x -= 0.548;
        span = 0.891*k;
        h = 1.769+0.775*a;
        sag = 0.571+0.333*b;
    }
    float radius = 0.012+0.022*a;
    if (j>=69 && j<104) {
        x = -0.779+0.631*(a-0.5);
        z = 1.721+0.46*b;
        h *= 0.456;
        span *= 0.637;
        sag *= 0.73;
    }
    if (j>=104 && j<130) {
        x = 0.651+0.237*(a-0.5);
        z = 2.283+0.261*b;
        h *= 0.291;
        span *= 0.336;
        sag *= 0.42;
        radius *= 0.53;
    }
    if (j>=130) {
        x = -2.777+0.523*a;
        z = 3.24+1.29*b;
        h *= 0.76;
        radius *= 0.687;
    }
    vec3 origin = vec3(x,0.0,z);
    vec3 v = vec3(span+wind,h+0.667*sag,0.674*(b-0.46));
    if (i<24) {
        bool close = j<7;
        origin = vec3(-1.971+0.428*(a-0.5),0.0,1.641+0.491*b);
        float rise = 1.131+0.293*c;
        if (!close) {
            origin = vec3(-0.684+0.429*(a-0.5),0.0,1.696+0.361*b);
            rise = 0.364+0.327*c;
        }
        sag = rise*(0.441+0.281*b);
        v = vec3(0.199+wind+0.31*(k-0.5),rise+sag,0.137*(b-0.37));
        radius = 0.00571;
        if (i<12) {
            origin += v-vec3(0.0,sag,0.0);
            float side = 1.0;
            if (i==1 || i==3 || i==9) { side = -1.0; }
            v = vec3((0.409+0.501*a)*side+wind,0.199+0.316*c+wind,0.26*(k-0.5));
            sag = v.y+0.377+0.231*k;
            radius = 0.026;
        }
    }
    if (pixel.x<1.0) { return vec4(origin,radius); }
    if (pixel.x<2.0) { return vec4(v,sag); }
    return vec4(a,b,c,k);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
