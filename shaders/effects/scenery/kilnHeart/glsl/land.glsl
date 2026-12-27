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
vec4 draw(vec2 pixel) {
    vec2 q = pixel/768.0;
    float grain = hashCell(ivec2(floor(pixel)));
    float bone = fbm(q*19.7);
    float soot = fbm(q*53.11+vec2(bone*2.7));
    vec2 st = q*97.0+vec2(0.431*soot);
    vec2 cell = floor(st);
    vec2 f = fract(st);
    float a = 5.0;
    float b = 5.0;
    for (int j = -1; j<2; j++) {
        for (int i = -1; i<2; i++) {
            vec2 k = vec2(float(i),float(j));
            vec2 r = k+vec2(hashCell(ivec2(cell+k)),hashCell(ivec2(cell+k+vec2(71.0))))-f;
            float d = dot(r,r);
            b = min(b,max(a,d));
            a = min(a,d);
        }
    }
    float line = 1.0-smoothstep(0.013,0.111,b-a);
    float fidelity = smoothstep(177.0,811.0,min(resolution.x,resolution.y));
    return vec4(bone,soot,mix(0.5,grain,0.57+0.43*fidelity),line*0.89);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
