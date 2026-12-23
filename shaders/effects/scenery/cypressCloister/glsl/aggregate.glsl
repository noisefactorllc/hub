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
uniform float sunlight;
uniform float sunAngle;
uniform float cypress;
uniform float patina;
uniform float warmth;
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

float strata(vec2 origin) {
    vec2 p = origin;
    float v = 0.0;
    float a = 0.52;
    for (int i = 0; i < 5; i++) {
        v += a*noise2(p);
        p = vec2(1.63*p.x-1.25*p.y,1.25*p.x+1.63*p.y)+vec2(8.31,3.17);
        a *= 0.5;
    }
    return v;
}


// A seamless tile of weathered plaster, quarry stone and fine mineral grain.
vec4 draw(vec2 pixel) {
    vec2 p = pixel/512.0;
    vec2 w = p*p*(vec2(3.0)-2.0*p);
    vec2 a = p*8.0;
    vec2 b = vec2(8.0,0.0);
    float f = mix(mix(strata(a),strata(a-b),w.x),mix(strata(a-b.yx),strata(a-b-b.yx),w.x),w.y);
    float n = mix(mix(noise2(a),noise2(a-b),w.x),mix(noise2(a-b.yx),noise2(a-b-b.yx),w.x),w.y);
    float h = hashCell(ivec2(pixel));
    f = 0.5+(f-0.5)*(0.67+0.64*patina);
    return vec4(f,n,h,mix(mix(noise2(8.0*a),noise2(8.0*(a-b)),w.x),mix(noise2(8.0*(a-b.yx)),noise2(8.0*(a-b-b.yx)),w.x),w.y));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
