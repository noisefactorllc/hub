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
uniform float fill;
uniform float pressure;
uniform float lamps;
uniform float weather;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float tide() { return 6.28318530718*fract(time); }
float bell(float x) { return exp(-x*x); }
float level() { return -0.291+0.761*fill+0.037*sin(2.0*tide()); }

// Each lintel has its own lip. The lowest outlets feed the wave
// surface and the ballistic particles with the same launch conditions.
vec4 spill(int k, int tier) {
    float wing = 1.0;
    if (k%2==0) { wing = -1.0; }
    float along = 0.834-0.097*wing+0.057*float(tier);
    if (k>=2) { along = 2.42+0.118*wing; }
    if (k>=4) { along = 1.418+0.137*wing; }
    if (k>=6) { along = 2.891+0.051*wing; }
    float lip = 0.703-0.134*float(tier);
    float angle = 0.213+0.011*pressure+0.0017*sin(2.0*tide());
    float y = 1.645+1.311*float(tier);
    float x = 1.041+wing*(0.009+0.021*pressure+cos(angle)*along-sin(angle)*lip);
    float z = 11.97-sin(angle)*along-cos(angle)*lip;
    float v = 0.094+pressure*(0.097+0.063*sin(17.91*float(k)));
    if (tier==0) { v = 0.428+pressure*(0.514+0.257*sin(17.91*float(k))); }
    if (k==8) { x = 1.041; z = 11.281; y = 2.471; }
    return vec4(x,y,z,v);
}
vec4 outlet(int k) { return spill(k,0); }

// Outside the lock, carry the wind waves on a gentler downstream current.
vec4 openCanal(vec2 p, float t) {
    vec2 drift = vec2(sin(t),cos(t));
    float curl = noise2(1.631*p+drift*0.633);
    float swell = 0.018*sin(3.66*p.y+3.0*t+0.83*sin(1.93*p.x));
    swell += 0.009*sin(8.37*p.y-3.21*p.x+7.0*t+curl*2.61);
    swell += 0.006*sin(5.87*p.y+6.23*p.x+4.0*t+0.53*drift.x);
    swell += 0.019*(curl-0.5);
    return vec4(level()+swell,0.036+0.092*curl,0.0,curl);
}

// The same ballistic outlets launch the falls, the impact ripples and
// the spray. Wind waves cross a faster current carried down the lock.
vec4 draw(vec2 pixel) {
    // Keep the chamber on its original lattice. Lengthen the outer cells
    // in stages aligned with the crest blocks.
    float row = floor(pixel.y)-512.0;
    row += min(row+64.0,0.0)+max(row-576.0,0.0);
    row += min(row+256.0,0.0)+max(row-768.0,0.0);
    vec2 p = (vec2(floor(pixel.x),row)-vec2(196.0,18.0))*0.025;
    float t = tide();
    float quiet = smoothstep(0.0,64.0,max(-row,row-511.0));
    if (quiet >= 1.0) { return openCanal(p,t); }
    float ripples = 0.0;
    float surf = 0.0;
    float spume = 0.0;
    for (int j = 0; j < 9; j++) {
        vec4 src = outlet(j);
        float fall = sqrt(max(0.0,(src.y-level())/4.905));
        vec2 delta = p-vec2(src.x,src.z-src.w*fall);
        float r2 = dot(delta,delta);
        if (r2 > 11.0) { continue; }
        float a = sqrt(r2);
        float wave = sin(18.7*a-8.0*t+0.41*float(j));
        ripples += wave*exp(-1.21*r2)*(1.0-0.41*exp(-15.0*r2));
        float band = exp(-1.871*r2);
        surf += band*(0.985+0.17*wave);
        spume += exp(-6.83*r2);
    }
    float skew = 0.361*sin(p.y*1.22+0.466*sin(t))+0.128*sin(3.11*p.y+3.0*t);
    float crossFlow = p.x-1.806-skew+0.164*(p.y-6.18);
    float rapid = bell(crossFlow*0.942)+0.42*bell((crossFlow+1.38)*1.79);
    float flow = sat(rapid+0.67*surf);
    float surge = t*5.0+7.92*p.y+skew+0.681*cos(5.91*p.x+3.0*t);
    vec2 drift = vec2(sin(t),cos(t));
    vec2 q = p+0.137*vec2(sin((surge-5.0*t)*0.631+3.0*t),cos(surge));
    // Two staggered drifts carry individual crests downstream without
    // reversing the current or snapping when a parcel is recycled.
    float u = fract(fract(time)*2.0);
    float v = fract(u+0.5);
    vec2 axis = vec2(-0.201,1.43);
    float h0 = noise2((q+axis*u)*3.37);
    float h1 = noise2((q+axis*v)*3.37);
    float churn = mix(h1,h0,0.5-0.5*cos(u*6.28318530718));
    float curl = noise2(1.631*p+drift*0.633);
    float breaker = noise2(5.71*q+vec2(0.411*sin(surge),0.37*cos(surge)));
    float fine = noise2(q*16.91+drift*0.61);
    float wave = 0.018*sin(3.66*p.y+3.0*t+0.83*sin(1.93*p.x));
    wave += 0.012*sin(11.36*p.y-3.21*p.x+7.0*t+curl*3.81);
    wave += 0.0069*sin(21.91*p.y+8.7*p.x+9.0*t+4.29*churn);
    wave += (0.043+0.069*flow)*(churn-0.51)+0.014*(breaker-0.49);
    wave += (0.42+0.58*pressure)*(0.037*ripples+0.027*flow*sin(surge+3.71*curl));
    float fold = 0.71*churn+0.28*breaker+0.19*curl+0.089*fine;
    float cell = bell((fold-0.675)*37.0)+0.57*bell((fold-0.831)*41.3);
    float aeration = flow*sat((wave-0.019)*14.4+0.82*churn);
    float foam = sat(spume*0.562+(1.34*cell+0.141*fine+0.26*breaker)*aeration*sat(rapid+surf));
    vec4 water = vec4(level()+clamp(wave,-0.121,0.121),flow,foam,churn);
    if (quiet > 0.0) { return mix(water,openCanal(p,t),quiet); }
    return water;
}

void main() { fragColor = draw(gl_FragCoord.xy); }
