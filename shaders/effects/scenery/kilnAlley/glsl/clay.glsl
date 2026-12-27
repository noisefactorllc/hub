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
uniform float heat;
uniform float glaze;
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
    for (int i = 0; i < 6; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}



vec4 draw(vec2 pixel) {
    vec2 q = pixel/960.0;
    float grain = hashCell(ivec2(floor(pixel)));
    float bone = fbm(q*19.7);
    float soot = fbm(q*53.11+vec2(bone*2.7));
    vec2 st = q*197.0+vec2(0.431*soot);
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
    return vec4(bone,soot,grain,line*(0.391+0.611*glaze));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
