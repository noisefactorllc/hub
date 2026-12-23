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
vec3 modeAt(vec2 v, vec2 k, float phi, float amplitude, float steep) {
    vec2 u = k*vec2(0.523598776,0.130899694);
    float a = dot(v,u)+phi;
    float s = sin(a);
    float peak = 1.0+2.0*steep*s;
    return amplitude*vec3(s+steep*(s*s-0.5),u*cos(a)*peak);
}
// Atlantic rollers cross the cove at a shallow angle. Return swells
// travel into the dominant train, breaking up the specular streaks.
vec4 draw(vec2 pixel) {
    vec2 v = (pixel-vec2(1.0))/32.0;
    float t = tau();
    // Bend the front over a shoal. Transport its slope through the
    // same coordinate change so the normal follows the curved crest.
    vec3 shoal = modeAt(v,vec2(1.0,2.0),0.091*sin(t)+0.81,0.691,0.0);
    shoal += modeAt(v,vec2(-1.0,5.0),t-1.33,0.241,0.0);
    vec2 bank = vec2(v.x,v.y+shoal.x);
    vec3 w = modeAt(bank,vec2(2.0,-14.0),-2.0*t,0.086,0.29);
    w += modeAt(bank,vec2(1.0,-19.0),-3.0*t+0.571,0.051,0.17);
    w = vec3(w.x,w.yz+w.z*shoal.yz);
    w += modeAt(v,vec2(-1.0,-9.0),-t+1.157,0.037,0.161);
    w += modeAt(v,vec2(-3.0,11.0),-2.0*t+1.517,0.021,0.171);
    w += modeAt(v,vec2(-7.0,19.0),4.0*t+0.951,0.014,0.171);
    w += modeAt(v,vec2(5.0,-31.0),-4.0*t,0.011,0.131);
    w += modeAt(v,vec2(-7.0,-42.0),-5.0*t+2.711,0.008,0.091);
    w += modeAt(v,vec2(6.0,-67.0),-6.0*t,0.0061,0.131);
    w += modeAt(v,vec2(13.0,-111.0),-8.0*t+0.317,0.0037,0.091);
    w += modeAt(v,vec2(-32.0,-43.0),7.0*t,0.0021,0.113);
    w *= 0.17+0.641*surf;
    return vec4(w,0.5+0.5*sin(dot(v,vec2(31.4159265,-12.304571))+11.13*w.x+7.0*t));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
