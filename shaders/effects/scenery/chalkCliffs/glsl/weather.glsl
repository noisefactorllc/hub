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
uniform float surf;
uniform float sunlight;
uniform float chalk;
uniform float turf;
uniform float warmth;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 48.0;
float wrapMod(float x, float m) { return x-m*floor(x/m); }
float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hash21(ivec2(i)),hash21(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hash21(ivec2(i+vec2(0.0,1.0))),hash21(ivec2(i+vec2(1.0))),f.x),f.y);
}

float fbm(vec2 q) {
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

float tau() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }

float mappedNoise(vec2 p, float period) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f*f*(vec2(3.0)-2.0*f);
    float y0 = wrapMod(i.y,period);
    float y1 = wrapMod(i.y+1.0,period);
    return mix(mix(hash21(ivec2(vec2(i.x,y0))),hash21(ivec2(vec2(i.x+1.0,y0))),u.x),
               mix(hash21(ivec2(vec2(i.x,y1))),hash21(ivec2(vec2(i.x+1.0,y1))),u.x),u.y);
}


float alongNoise(vec2 p, float cycles) {
    return mappedNoise(p*(cycles/PERIOD_Z),cycles);
}
float cove(float z) { return wrapMod(z+9.0,PERIOD_Z)-24.0; }
float strata(vec3 p) {
    float z = TAU*(p.z/PERIOD_Z);
    return p.y+0.187*sin(z*2.0+0.241*p.x)+0.016*p.x+0.056*sin(0.91*p.x+3.0*z);
}
float inshore(float z) {
    float a = z*(TAU/PERIOD_Z);
    return 0.17+0.89*sin(3.0*a-1.1)+1.11*sin(2.0*a+0.13)-1.171*bell(0.61*(cove(z)-13.0))-3.971*bell(0.41*(cove(z)+10.5));
}
// Billows advect in a sheared layer. Red stores humidity, green
// holds the irregular ceiling. Thin ice clouds run above the cumulus.
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(256.0,64.0))/36.0;
    float t = tau();
    vec2 q = p+vec2(0.113*sin(t),0.061*cos(t));
    vec2 v = vec2(1.17*q.x+0.17*q.y,1.31*q.y);
    float lobe = fbm(v*1.571+vec2(2.171,7.39));
    float vapor = fbm(q*4.71+vec2(0.57*lobe+0.13*cos(t),0.31*lobe));
    float wisps = fbm(vec2(q.x*4.41,q.y*13.31)+vec2(0.731*vapor,0.33*vapor));
    float mass = 0.537*lobe+0.351*vapor+0.127*wisps+0.091*noise2(q*19.71+vec2(vapor));
    float h = 0.809+0.471*vapor-0.167*wisps;
    return vec4(mass,h,vapor,wisps);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
