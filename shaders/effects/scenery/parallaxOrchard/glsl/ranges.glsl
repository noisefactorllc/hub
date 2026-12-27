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
uniform float sunset;
uniform float storm;
uniform float curl;
uniform float ferrous;
uniform float sway;
uniform float charge;
uniform float buoyancy;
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

float sq(float a) { return a*a; }

float bell(float d) { return exp(-d*d); }

float summit(vec2 dir, float layer) {
    vec2 p = dir*(6.711+layer*3.71)+vec2(13.117*layer);
    float h = fbm(p);
    float rough = fbm(p*5.71+vec2(3.71))*0.49;
    float ridge = 1.0-abs(2.0*h-1.0);
    float alpine = fbm(p*9.13+vec2(0.1,layer));
    float ground = (0.019+0.019*sq(ridge)+0.029*rough);
    ground += (0.49-abs(alpine-0.49))*0.051;
    float crest = 0.059*exp(-26.71*abs(dir.x-0.077+layer*0.49))*(0.63+0.97*alpine);
    crest += 0.053*exp(-19.0*abs(dir.x-0.591+layer*0.11))*(0.53+1.11*alpine);
    crest -= 0.061*bell((dir.x-0.261)*12.3);
    return ground+crest-0.029*layer;
}
// The silhouettes are functions of azimuth alone. Evaluate the strata
// once per meridian and retain the full horizontal sampling density.
vec4 draw(vec2 pixel) {
    float w = (pixel.x/1728.0-0.5)*2.0;
    float theta = w*(1.183+1.95859265*abs(w));
    vec2 v = vec2(sin(theta),cos(theta));
    return vec4(summit(v,0.0),summit(v,1.0),summit(v,2.0),1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
