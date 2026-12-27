#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
precision highp sampler2D;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float approach;
uniform float altitude;
uniform float veil;
uniform float motes;
uniform float focus;
uniform float scan;
uniform float ion;
uniform sampler2D landTex;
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

float fbm4(vec2 q) {
    vec2 p = q;
    float a = 0.51;
    float v = 0.0;
    for (int i = 0; i < 4; i++) {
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

vec4 landAt(vec2 p) {
    vec2 uv = vec2(p.x/(2.619*(p.y+4.0))+0.5,log(max(0.0001,1.0+p.y/4.0))/2.917);
    vec2 px = clamp(uv*vec2(1024.0,704.0)-vec2(0.5),vec2(0.0),vec2(1022.999,702.999));
    ivec2 i = ivec2(px);
    vec2 f = fract(px);
    return mix(mix(texelFetch(landTex,i,0),texelFetch(landTex,i+ivec2(1,0),0),f.x),
               mix(texelFetch(landTex,i+ivec2(0,1),0),texelFetch(landTex,i+ivec2(1,1),0),f.x),f.y);
}
// Plant the rushes in the moss, thinning the cover on bare rock.
// At a fixed root the height and lean survive every camera move.
vec4 draw(vec2 pixel) {
    vec2 id = floor(pixel);
    float seed = hashCell(ivec2(id));
    float x = (id.x-23.87+0.71*seed)*0.719;
    float z = 0.577+0.439*id.y+0.338*hashCell(ivec2(id+vec2(141.0,231.0)));
    vec4 bed = landAt(vec2(x,z));
    float cluster = noise2(vec2(x,z)*1.09);
    float density = smoothstep(0.211,0.731,0.463*cluster+0.319*bed.z+0.473*seed);
    float h = (0.11+0.431*density)*(1.0-0.84*bed.y)*smoothstep(-0.061,0.017,bed.x);
    h *= 0.533+0.517*hashCell(ivec2(id+vec2(7.0,13.0)));
    h *= 1.0+0.263*(1.0-smoothstep(3.0,6.3,z))*smoothstep(0.67,2.37,abs(x));
    return vec4(x,bed.x-0.046,z,h);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
