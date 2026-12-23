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
// Side elevation. A worn bench at the water line is undercut
// independently of the fluted dry wall and collapsed grass edge.
vec4 draw(vec2 pixel) {
    float z = (pixel.y-1.0)/32.0;
    float y = pixel.x/32.0-1.0;
    float a = TAU*z/PERIOD_Z;
    float coast = inshore(z);
    float bed = strata(vec3(coast,y,z));
    float joint = z+0.33*sin(6.0*a)+0.081*y+0.139*alongNoise(vec2(y,z),89.0);
    float seam = abs(fract(18.0*joint/PERIOD_Z)-0.5);
    float pier = alongNoise(vec2(y*0.047,joint),23.0);
    float groove = abs(alongNoise(vec2(y*0.11,joint),57.0)-0.43);
    float flute = 1.031*(pier-0.5)+0.447*smoothstep(0.17,0.48,seam);
    flute += 0.179*(1.0-smoothstep(0.017,0.131,groove));
    float cleft = 1.17*bell(1.17*(cove(z)-7.271))+1.611*bell(1.47*(cove(z)+5.0));
    float band = alongNoise(vec2(5.1*bed+41.0,z),41.0);
    float block = alongNoise(vec2(y+2.47,z),101.0);
    float grit = alongNoise(vec2(y+block*0.21,z),249.0);
    float lump = 0.27*(block-0.5)+0.117*(grit-0.5)+0.131*(band-0.5);
    float height = 6.081+0.526*sin(3.0*a-1.31)+0.79*sin(2.0*a-2.17);
    height -= 2.671*bell(0.39*(cove(z)+10.7));
    height += 0.63*(pier-0.5)+0.38*(alongNoise(vec2(3.89,z),65.0)-0.5);
    float cap = smoothstep(height-0.71,height+0.191,y);
    float foot = 0.371*bell((y-0.391)*2.93)-0.17*bell((y-0.061)*9.0);
    float x = coast+flute+cleft+foot+lump+0.057*y;
    x += cap*((0.31+0.34*turf)*block+0.119)-0.321*smoothstep(1.37,3.71,y);
    return vec4(x,height-0.43*cleft,flute+cleft,grit);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
