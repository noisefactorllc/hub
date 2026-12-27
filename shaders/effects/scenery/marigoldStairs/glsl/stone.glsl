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
uniform float turquoise;
uniform float sunlight;
uniform float focus;
uniform float motes;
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
    for (int i = 0; i < 5; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}

float phase() { return fract(time)*6.28318530718; }

vec4 draw(vec2 pixel) {
    vec2 p = pixel/896.0;
    float t = phase();
    float vein = fbm(p*11.731);
    float grit = fbm(p*61.931+vec2(1.411*vein));
    float sand = hashCell(ivec2(floor(pixel)));
    vec2 cell = p*21.17+vec2(0.719*vein+sin(21.31*p.y+t)*0.211,0.411*grit);
    vec2 f = fract(cell);
    float first = 9.0;
    float second = 9.0;
    for (int y = -1; y<2; y++) {
        for (int x = -1; x<2; x++) {
            vec2 k = vec2(float(x),float(y));
            vec2 q = k+floor(cell);
            vec2 delta = k+vec2(0.5)+0.421*sin(vec2(hashCell(ivec2(q)),hashCell(ivec2(q+vec2(11.31))))*19.17+vec2(t,t*2.0))-f;
            float d = dot(delta,delta);
            second = min(second,max(d,first));
            first = min(first,d);
        }
    }
    float line = 1.0-smoothstep(0.009,0.128,second-first);
    float web = 1.0-smoothstep(0.0,0.361,second-first);
    return vec4(vein,grit,sand,line*(0.411+1.43*first)+0.291*web);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
