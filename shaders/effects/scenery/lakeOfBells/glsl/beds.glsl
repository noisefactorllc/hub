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
uniform float dawn;
uniform float patina;
uniform float mist;
uniform float rings;
uniform float ripples;
uniform float petals;
uniform float motes;
uniform float focus;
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

float clockPhase() { return 6.28318530718*fract(time); }
vec3 camera() {
    float t = clockPhase();
    return vec3((travel-0.5)*1.72,0.638+0.29*(altitude-0.5)+0.033*sin(3.0*t),1.96*(approach-0.5));
}

vec3 viewRay(vec2 uv) {
    float t = clockPhase();
    float upright = 1.0-smoothstep(0.6,1.48,resolution.x/resolution.y);
    vec2 p = turn((uv-vec2(0.5))*resolution/min(resolution.y,resolution.x*1.16),0.014*sin(2.0*t));
    vec2 yz = turn(vec2(p.y,0.989+0.028*upright),-0.096-0.068*upright+0.016*cos(2.0*t));
    vec2 xz = turn(vec2(p.x,yz.y),0.084*(travel-0.5)-0.205*upright+0.014*sin(t));
    return normalize(vec3(xz.x,yz.x,xz.y));
}
vec3 sunway() {
    return normalize(vec3(-0.367,0.142+0.168*dawn,1.0));
}

// Floating leaves are anchored in the lake. Small rotations, lift and
// translation have independent phases and retrace the same closed orbit.
vec4 draw(vec2 pixel) {
    int i = int(pixel.y);
    float k = float(i);
    float t = clockPhase();
    float id = hashCell(ivec2(vec2(k,11.0)));
    float seed = hashCell(ivec2(vec2(k,116.0)));
    float side = 1.0-4.0*fract(k*0.5);
    float row = floor(k/8.0);
    float lane = float((i/2)%4);
    float z = 1.29+row*0.574+0.461*seed;
    float x = 0.71+0.461*z+0.36*sin(1.91*z+0.61*side)+0.59*lane+0.283*id;
    float rad = 0.172+0.251*hashCell(ivec2(vec2(k,27.0)));
    float bloom = 0.0;
    if (i==0) { x = 1.963; z = 2.951; bloom = 0.918; rad = 0.243; }
    if (i==1) { x = 2.379; z = 2.903; bloom = 1.123; rad = 0.26; }
    if (i==2) { x = 3.271; z = 4.431; bloom = 0.817; }
    if (i==3) { x = 3.751; z = 5.481; bloom = 0.769; }
    if (i==4) { x = 1.763; z = 1.974; rad = 0.462; }
    if (i==5) { x = 1.987; z = 1.943; rad = 0.281; }
    if (i==6) { x = 1.309; z = 1.169; rad = 0.386; }
    if (i==7) { x = 1.421; z = 1.327; rad = 0.226; }
    if (i==9) { x = 2.171; z = 3.057; bloom = -0.55; rad = 0.126; }
    if (i==16) { x = 2.744; z = 3.239; bloom = -0.62; }
    if (i==23) { x = 2.169; z = 2.457; rad = 0.236; }
    if (i==11) { x = 2.62; z = 3.971; rad = 0.29; bloom = 0.842; }
    if (i==8) { x = 1.483; z = 1.911; rad = 0.31; }
    if (i==19) { x = 3.51; z = 3.674; rad = 0.31; }
    if (i==13) { x = 2.471; z = 1.681; rad = 0.34; }
    if (i==17) { x = 2.312; z = 2.161; rad = 0.177; }
    if (i==71) { x = 1.683; z = 2.167; rad = 0.205; }
    if (i==73) { x = 1.581; z = 1.683; rad = 0.181; }
    float a = id*161.27;
    vec2 pos = vec2(side*x,z)+0.063*vec2(cos(t+a),sin(2.0*t+a));
    float r = rad*(0.67+0.53*petals);
    float h = 0.009+0.004*sin(3.0*t+a);
    if (pixel.x<1.0) { return vec4(pos.x,h,pos.y,r); }
    float tilt = sq(seed)*r*0.133;
    float arch = r*(0.033+0.091*seed);
    return vec4(a+0.133*sin(t+a),tilt,arch,bloom*(0.61+0.58*petals));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
