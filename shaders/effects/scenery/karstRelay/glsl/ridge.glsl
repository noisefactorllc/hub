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
uniform float sag;
uniform float sunrise;
uniform float overgrowth;
uniform float haze;
uniform float enamel;
uniform float swing;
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
float wrap(float v, float per) { return per*fract(v/per+0.5)-0.5*per; }
float bell(float v) { return exp(-v*v); }
float taper(float y) { return 0.0171*(y+13.0); }
float bedJoint(float layer) {
    return max(0.0,0.107-0.671*abs(fract(layer)-0.5));
}
float bedding(vec3 p) { return 0.431*p.y+0.079*p.x; }
float cycle() { return 6.28318530718*fract(time); }
float lineHeight(float z) {
    float x = wrap(z-10.0,48.0)/24.0;
    return (x*x-1.0)*(1.171+0.511*sag);
}
vec3 camera() {
    float z = 48.0*fract(travel);
    float t = cycle();
    return vec3(-2.137+0.111*sin(3.0*t)+0.191*(approach-0.5),lineHeight(z)-3.041+(altitude-0.5)*1.1,z);
}
vec3 viewRay(vec2 uv) {
    float t = cycle();
    float tall = 1.0-smoothstep(0.69,1.59,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.157*resolution.x);
    p = turn(p,0.023*sin(3.0*t+0.431)+0.009*cos(t));
    vec2 yz = turn(vec2(p.y,1.073-0.307*tall),0.103+0.031*sin(2.0*t+0.171)+0.031*tall);
    vec2 xz = turn(vec2(p.x,yz.y),-0.057-0.121*(approach-0.5)-0.071*tall);
    return normalize(vec3(xz.x,yz.x,xz.y));
}
vec3 sun() { return normalize(vec3(-0.311,0.049+0.043*sunrise,1.0)); }
vec4 draw(vec2 pixel) {
    float x = (pixel.x-1024.0)/291.0;
    float id = floor(pixel.y);
    float r = fbm(vec2(x*3.517,id*14.371));
    float ribs = fbm(vec2(x*33.71,id+43.11));
    float mist = fbm(vec2(x*7.17,21.73-id));
    float scar = abs(fbm(vec2(x*5.13,9.17-id))-0.53);
    float height = 0.007+0.113*abs(x+0.231)-0.039*id+0.173*(r-0.491)+0.023*(ribs-0.5);
    height += 0.067*(scar-0.13)+0.0031*hashCell(ivec2(floor(pixel)));
    float light = fbm(vec2(x*13.71,id+1.17))-0.31*scar;
    return vec4(height+0.03*(sunrise-0.5),light,ribs,mist);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
