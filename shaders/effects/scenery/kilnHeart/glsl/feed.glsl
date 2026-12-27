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
uniform float incline;
uniform float lift;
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

float turnTime() { return fract(time)*6.28318530718; }
float bell(float a) { return exp(-a*a); }
float sideOf(float x) { return 2.0*step(0.0,x)-1.0; }
float reciprocal(float x) { return sideOf(x)/max(0.00000001,abs(x)); }
vec3 inverseRay(vec3 d) {
    return (2.0*step(vec3(0.0),d)-vec3(1.0))/max(abs(d),vec3(0.00000001));
}
vec3 camera() {
    return vec3(2.717*(travel-0.5),2.719+0.93*(altitude-0.5),2.19*(approach-0.5));
}
vec3 sun() { return vec3(-0.213,1.0,0.171); }
vec2 projectSun(vec3 p) {
    return (p.xz-p.y*sun().xz-vec2(0.0,14.31))/12.0;
}
// The tilt frame carries the tooth roots, heated rims, suspension
// and discharge nozzles. Only the rim and teeth turn in this frame.
float wheelR(float k) { return 1.817+1.907*k; }
float wheelA(float k) {
    return (incline-0.51)*(0.173-0.049*k)*cos(2.91*k)+0.023*sin(turnTime()+k*2.1);
}
float spin(float k) {
    float t = turnTime();
    return t*(1.0-4.0*fract(0.5*k))+0.079*sin(3.0*t+k)+0.191*k;
}
float gauge(float k) { return 0.193+0.061*k; }
vec3 wheel(float k) {
    return vec3(0.0,5.371+1.373*k+0.719*(lift-0.5),14.31);
}
vec3 axial(float k) {
    float a = wheelA(k);
    return vec3(0.0,cos(a),sin(a));
}
vec3 radiusAxis(float k, float theta) {
    float a = wheelA(k);
    return vec3(cos(theta),-sin(theta)*sin(a),sin(theta)*cos(a));
}
// Feed points are attached to the fixed collars while each ring turns.
vec4 draw(vec2 pixel) {
    int i = int(pixel.y);
    float side = 1.0-2.0*float(i%2);
    float j = float(i);
    if (i>=17) {
        float x = 0.171+0.117*(j-18.5);
        float z = 14.31-sqrt(sq(4.047)-sq(x));
        if (pixel.x<1.0) { return vec4(x,2.09,z,0.027+0.021*bell(j-18.5)); }
        return vec4(0.113*(j-18.5)+0.131,-0.113,0.0,0.0);
    }
    if (i>=15) {
        if (pixel.x<1.0) { return vec4(side*4.181,3.451,9.91,0.071); }
        return vec4(-side*0.491,0.0,0.0,0.0);
    }
    float k = floor(j/5.0);
    float a = -1.571+float(i%5)*1.256637061+0.173*(k-2.0);
    vec3 radial = radiusAxis(k,a);
    vec3 axis = axial(k);
    vec3 root = wheel(k)+radial*(wheelR(k)+0.039)-axis*(gauge(k)+0.391);
    float r = 0.011;
    if (i==1) { r = 0.163; }
    if (i==2) { r = 0.051; }
    if (i==6 || i==9 || i==11 || i==14) { r = 0.029; }
    if (pixel.x<1.0) { return vec4(root,r); }
    vec2 shift = -0.081*radial.xz;
    return vec4(shift,2.09*(1.0-step(2.0,k)),0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
