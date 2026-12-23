#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float surf;
uniform float foam;
uniform float basalt;
uniform float horizonGlow;
uniform float mist;
uniform float exposure;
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

// Shared weather and mineral field. The two nearest fracture nuclei
// give a distance to the split. Grain and pits live at finer scales.
vec4 draw(vec2 pixel) {
    vec2 q = pixel/576.0;
    vec2 p = q*23.0;
    float large = fbm(q*7.0);
    float grain = noise2(p*10.61);
    float dust = hashCell(ivec2(floor(pixel)));
    vec2 j = p+vec2(large*1.4,0.17*noise2(p*2.11)+0.051*grain);
    float near1 = 10.0;
    float near2 = 10.0;
    for (int i = 0; i<9; i++) {
        vec2 u = floor(j)+vec2(float(i%3),float(i/3))-vec2(1.0);
        vec2 r = u-j+vec2(hashCell(ivec2(u)),hashCell(ivec2(u+vec2(61.0))));
        float d = dot(r,r);
        near2 = min(near2,max(near1,d));
        near1 = min(near1,d);
    }
    float seam = sqrt(near2)-sqrt(near1);
    float cut = smoothstep(0.0,0.061+0.053*basalt,seam);
    float rinds = abs(noise2(j*3.51)-0.5);
    float slag = 0.41*large+0.076*cut+0.054*grain+0.171*rinds+0.133*grain+0.091*dust+0.121*sqrt(near1);
    return vec4(large,slag,cut,dust);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
