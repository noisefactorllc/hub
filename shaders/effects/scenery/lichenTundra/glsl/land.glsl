#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float altitude;
uniform float aurora;
uniform float lichen;
uniform float foliage;
uniform float ripples;
uniform float stars;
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

float wave() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float cp(float q) { return 6.28318530718*fract(q/24.0); }
float tile(vec2 p, vec2 count) {
    vec2 l = floor(p);
    vec2 f = fract(p);
    f *= f*(vec2(3.0)-2.0*f);
    vec2 a = l-count*floor((l+vec2(0.5))/count);
    vec2 b = a+vec2(1.0);
    b -= count*floor((b+vec2(0.5))/count);
    return mix(mix(hashCell(ivec2(a)),hashCell(ivec2(vec2(b.x,a.y))),f.x),
               mix(hashCell(ivec2(vec2(a.x,b.y))),hashCell(ivec2(b)),f.x),f.y);
}

float braid(float z) {
    float a = cp(z);
    return 0.497*sin(a*2.0-0.97)+0.307*cos(a*3.0+0.913)-0.533*sin(a-0.56);
}

vec3 camera() {
    float t = wave();
    float z = fract(travel)*24.0;
    float x = 0.617*braid(z+1.33)+2.511*(drift-0.5)+0.147*sin(t);
    float h = 1.313+0.719*(altitude-0.5)+0.079*cos(cp(z)*2.0-1.681);
    return vec3(x,h,z);
}

vec3 viewRay(vec2 uv) {
    float t = wave();
    float tall = 1.0-smoothstep(0.67,1.537,resolution.x/resolution.y);
    vec2 p = (uv-vec2(0.5))*resolution/min(resolution.y,1.211*resolution.x);
    p = turn(p,0.0091*sin(t*2.0+0.37));
    vec2 yz = turn(vec2(p.y,1.031-0.193*tall),0.073+0.097*(altitude-0.51)+0.014*sin(t));
    vec2 xz = turn(vec2(p.x,yz.y),0.026+0.057*tall-0.039*sin(t+0.71)+0.101*(drift-0.5));
    return normalize(vec3(xz.x,yz.x,xz.y));
}
float anchor() { return floor(camera().z*32.0); }
// Two cuts through a gravel outwash fan reunite below the moraine.
// Hummocks, rock caps and the thinner mats below them share one surface.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(576.0,-anchor()))/32.0;
    float a = cp(p.y);
    float x = p.x;
    float big = tile(p*vec2(0.829,0.75),vec2(256.0,18.0));
    float rise = tile(p*2.0+vec2(2.31*big),vec2(256.0,48.0));
    float mat = tile(p*vec2(4.19,4.0)+vec2(big,rise),vec2(512.0,96.0));
    float tuft = tile(p*11.0,vec2(1024.0,264.0));
    float grit = hashCell(ivec2(vec2(floor(pixel.x),floor(fract(p.y/24.0)*768.0))));
    float bend = braid(p.y);
    float split = 1.271+1.037*cos(a-0.119)+0.271*sin(2.0*a+0.713);
    float left = bend-split-0.411*sin(2.0*a-0.447);
    float right = 0.717*bend+split+0.389*sin(3.0*a);
    float sweep = 0.577*sin(3.0*a+0.341)+0.243*cos(5.0*a);
    left += sweep;
    right += sweep;
    float cut = min(abs(x-left)-(0.719+0.137*sin(a*3.0)),abs(x-right)-(0.663-0.137*cos(2.0*a)));
    float edge = cut+(big-0.5)*0.337+(rise-0.5)*0.159+0.041*(mat-0.5);
    float dry = smoothstep(-0.157,0.297,edge);
    float hill = 0.033+0.123*big+0.063*rise+0.043*sq(mat);
    hill += 0.097*bell((x-bend)*1.761)*smoothstep(0.71,1.19,split);
    hill += 0.117*sq(sin(0.57*x+a))*smoothstep(3.0,9.0,abs(x));
    float nest = sat(0.51*big+0.31*mat+0.209*tuft);
    float rock = smoothstep(0.769,0.881,0.613*rise+0.359*mat+0.067*tuft);
    float stone = sqrt(rock)*0.093+0.013*tuft;
    float zone = tile(p*vec2(1.77,1.75)+vec2(3.17,5.23),vec2(1024.0,42.0));
    float frost = smoothstep(0.657-0.173*lichen,0.799-0.173*lichen,0.621*zone+0.196*mat+0.211*tuft);
    float cranberry = smoothstep(0.553-0.097*foliage,0.817-0.137*foliage,nest+0.091*cos(x*3.073-a*2.0+0.53)+0.131*bell(length(vec2(x*1.731,sin(a-0.651)*4.71))));
    float moss = 0.063*frost*lichen+0.071*cranberry*foliage;
    hill += 0.109*bell((x+0.61)*1.71)*bell(3.31*sin(a-0.713))+0.081*bell(x*1.41)*bell(5.37*sin(a-1.43));
    hill += 0.039*bell((big-0.531)*7.73);
    float y = mix(-0.193-0.063*big,hill+moss,dry)+stone+0.011*(grit-0.5);
    return vec4(y,frost,cranberry,rock);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
