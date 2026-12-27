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
uniform float revolve;
uniform float tide;
uniform float basalt;
uniform float rain;
uniform float patina;
uniform float ember;
uniform float storm;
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

float bell(float x) { return exp(-x*x); }

// A cliff profile varies with azimuth alone. Keep its height and strata
// at the probe's own angular pitch for all elevations.
vec4 draw(vec2 pixel) {
    float signedX = pixel.x-544.0;
    float xPixel = abs(signedX);
    float w = (xPixel+3.25*max(0.0,xPixel-416.0))/960.0;
    w *= 2.0*step(0.0,signedX)-1.0;
    float angle = w*(1.217+1.92459265*abs(w));
    vec2 dir = vec2(sin(angle),cos(angle));
    float x = mix(angle,sin(angle),smoothstep(1.31,2.711,abs(angle)));
    int k = int(pixel.y);
    float layer = float(k);
    float ridge = fbm(dir*vec2(9.71,5.171)+vec2(9.171*layer));
    float rise = smoothstep(-0.451+0.089*layer,0.119+0.137*layer,x);
    float scree = fbm(dir*91.71+vec2(1.19*ridge+0.79*layer));
    float h = 0.037+0.061*(ridge-0.371)-0.029*layer+0.191*rise+0.041*(scree-0.5);
    h *= smoothstep(-0.461+0.131*layer,-0.331+0.213*layer,x);
    if (k==0) {
        h += 0.033*bell((x+0.467)*97.0)+0.033*bell((x+0.371)*29.1);
        h += 0.011*(scree-0.451);
    }
    return vec4(h,ridge,scree,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
