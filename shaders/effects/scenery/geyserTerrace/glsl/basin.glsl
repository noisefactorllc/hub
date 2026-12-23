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
uniform float steam;
uniform float minerals;
uniform float turquoise;
uniform float sunlight;
uniform float warmth;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;
const float TIER_SCALE = 3.08;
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

float sat(float x) { return clamp(x,0.0,1.0); }
float sq(float x) { return x*x; }
float bell(float x) { return exp(-x*x); }
float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hash21(ivec2(vec2(i.x, y0))), hash21(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hash21(ivec2(vec2(i.x, y1))), hash21(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

float fbm3Z(vec2 p, float repY) {
    float v = 0.0;
    float a = 0.52;
    vec2 q = p;
    float r = repY;
    for (int i = 0; i < 3; i++) {
        v += a * noise2Z(q, r);
        q = vec2(q.x * 2.0 + 7.13, q.y * 2.0);
        r *= 2.0;
        a *= 0.48;
    }
    return v;
}

float fbm4(vec2 p) {
    float s = 0.0;
    float a = 0.5;
    vec2 q = p;
    for (int i = 0; i < 4; i++) {
        s += a * noise2(q);
        q = vec2(0.80 * q.x - 0.60 * q.y, 0.60 * q.x + 0.80 * q.y) * 2.03 + vec2(13.7, 9.3);
        a *= 0.5;
    }
    return s;
}

float rimstoneCellZ(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    float d1 = 4.0;
    float d2 = 4.0;
    for (int dy = -1; dy <= 1; dy++) {
        for (int dx = -1; dx <= 1; dx++) {
            vec2 g = vec2(float(dx), float(dy));
            float cy = wrapMod(i.y + g.y, repY);
            vec2 id = vec2(i.x + g.x, cy);
            vec2 o = vec2(hash21(ivec2(id + vec2(13.0, 29.0))), hash21(ivec2(id + vec2(57.0, 83.0))));
            vec2 r = g + vec2(0.16) + 0.68 * o - f;
            float d = dot(r, r);
            if (d < d1) {
                d2 = d1;
                d1 = d;
            } else {
                d2 = min(d2, d);
            }
        }
    }
    return sqrt(d2) - sqrt(d1);
}

// Cascading left-to-right travertine hillside with broad scalloped shelves & dramatic left-bank stalactite cascades
float macroSlope(vec2 xz, float zScroll) {
    float pzLin = xz.y + zScroll;
    float a = pzLin * (TAU / PERIOD_Z);
    // Overlapping spring heads lay down broad crescents. Distance to
    // the source wraps with the flight instead of resetting the shelf.
    float rough = fbm3Z(vec2(xz.x*0.44,pzLin*0.375),9.0)-0.5;
    float w = xz.x+2.24*rough+0.54*cos(3.0*a+0.36*xz.x);
    float dz = wrapMod(pzLin-9.31+12.0,24.0)-12.0;
    float d = length(vec2(w+6.58,dz*0.89+1.43*rough));
    float d2 = length(vec2(w+6.88,(wrapMod(pzLin-18.71+12.0,24.0)-12.0)*1.23));
    float d3 = length(vec2(w+6.83,(wrapMod(pzLin-1.17+12.0,24.0)-12.0)*1.41));
    float west = 1.18*(1.0-smoothstep(1.23,6.36,d));
    west = max(west,1.02*(1.0-smoothstep(0.62,6.01,d2)));
    west = max(west,1.41*(1.0-smoothstep(1.07,6.42,d3)));
    float channel = xz.x+0.79*cos(4.0*a-3.19)+0.67*sin(2.0*a)+3.69*rough;
    float grade = 0.294*smoothstep(1.91,6.11,channel);
    float bump = 0.171*sin(a+xz.x*0.46)+0.079*cos(2.0*a-xz.x*0.601);
    float seep = noise2Z(vec2(1.31*w,pzLin*1.25),30.0)-0.5;
    float shield = max(west,0.56*(1.0-smoothstep(-8.1,-2.11,xz.x)));
    return 0.547+shield+grade+0.611*bump+rough*0.267+0.061*seep
        -0.049*bell(0.93*(xz.x-1.64))*bell(0.53*(wrapMod(pzLin+8.44,24.0)-12.0));
}

// Evaluate stepped travertine rimstone terraces: x = rockH, y = waterH, z = raised calcified ivory rim lip
vec4 evalTerrace(vec2 xz, float zScroll) {
    float pzLin = xz.y + zScroll;
    float m = macroSlope(xz, zScroll);
    float tiers = m * TIER_SCALE;
    float tid = floor(tiers);
    float f = fract(tiers);

    // Steep sculpted vertical fluted stalactite face on each terrace riser + scalloped overhanging lip
    float stepRise = smoothstep(0.019,0.227,f);
    float rimLip = exp(-sq((f - 0.20) * 15.0)) * 0.044 + exp(-sq((f - 0.96) * 18.0)) * 0.032;
    float fineFlute = (noise2Z(xz*13.25,318.0)-0.37)*0.041*bell((f-0.13)*11.2);
    float basinMask = smoothstep(0.20, 0.33, f) * (1.0 - smoothstep(0.87, 0.96, f));
    float microCrust = (noise2Z(vec2(xz.x * 5.6, pzLin * 5.0), 120.0) - 0.5) * 0.020;

    // Intricate miniature cellular rimstone micro-dams across the shallow ochre/turquoise shelves
    vec2 fault = vec2(noise2Z(xz*1.75,42.0),noise2Z(xz*1.25,30.0))-vec2(0.5);
    vec2 cells = vec2(xz.x*1.16+0.49*sin(4.8*m),pzLin*1.5+0.71*m);
    cells += 0.43*fault+vec2(0.14*sin(6.11*xz.x+0.84*noise2Z(xz*6.0,144.0)),0.21*cos(xz.x*4.17));
    float cellEdge = rimstoneCellZ(cells,36.0);
    float fine = noise2Z(vec2(xz.x*14.0,pzLin*14.0),336.0);
    float basin = noise2Z(vec2(xz.x*0.28+0.17*m,pzLin*(7.0/PERIOD_Z)),7.0);
    float seep = fbm3Z(vec2(xz.x*1.48+0.31*basin,pzLin*1.75),42.0);
    float edge = abs(f-0.56);
    float microDam = (1.0-smoothstep(0.009,0.073,cellEdge+0.046*(fine-0.47)))*(1.0-smoothstep(0.23,0.38,edge));
    float y = TAU*pzLin/PERIOD_Z;
    float ridge = 0.51*cos(y-0.92)+0.33*cos(3.0*y-2.7)+0.16*cos(5.0*y+1.1);
    float runoff = smoothstep(0.21,0.82,0.42*basin+0.17*seep+0.47*ridge+0.041*xz.x);
    float apron = smoothstep(0.369,0.69,0.46*basin+0.29*seep+0.16*runoff+0.018*xz.x);
    apron = mix(apron,0.97,smoothstep(0.28,0.69,ridge+0.117*seep)*smoothstep(-5.0,-1.6,xz.x));
    float crust = mix(0.179,0.96,apron);
    float fill = 0.037+0.453*sq(1.0-apron);
    float stepZ = 0.83*sin(4.0*y+0.26)+0.66*sin(2.0*y+0.73)+0.314*seep;
    float crescent = xz.x-2.11-0.891*cos(3.0*y)-0.67*sq(stepZ)-0.71*fault.x-0.73*(basin-0.51);
    float lobe = bell((crescent+0.54*(seep-0.5))*5.21)*smoothstep(0.28,0.72,basin+0.38*seep-0.18*stepZ);
    float rockH = (tid+stepRise)/TIER_SCALE+rimLip+fineFlute+microDam*crust*0.027;
    rockH += microCrust+0.023*(fine-0.52)+0.043*(seep-0.53)*apron;
    rockH -= fill*basinMask;
    float cap = (tid+0.862)/TIER_SCALE+0.148*lobe+0.057*(seep-0.52)+0.021*(fine-0.51);
    rockH = mix(rockH,max(rockH,cap),smoothstep(0.033,0.519,lobe)*basinMask);
    float waterH = (tid+0.964)/TIER_SCALE-0.017*apron;
    float mouth = smoothstep(0.155,0.24,f)*(1.0-smoothstep(0.91,0.986,f));
    float pool = smoothstep(-10.0,-6.1,xz.x)*(1.0-smoothstep(6.41,12.51,xz.x));
    float t = TAU*fract(time);
    float waves = 0.0037*sin(6.13*xz.x+66.0*(TAU/PERIOD_Z)*pzLin-2.0*t);
    waves += 0.0022*sin(11.17*xz.x-99.0*(TAU/PERIOD_Z)*pzLin+3.0*t);
    float liquid = mix(rockH-0.135,waterH+waves,mouth*pool);
    return vec4(rockH,liquid,sat(17.0*rimLip+0.37*microDam*crust+0.68*lobe),apron);
}

vec4 draw(vec2 px) {
    vec2 q = (px-vec2(480.5,0.5))*(24.0/1024.0);
    // Keep the full grid pitch in the foreground. Both changes of
    // pitch fall on block boundaries, so a cell stays bilinear.
    float shoulder = min(q.x+5.625,0.0)+max(q.x-5.625,0.0);
    float farBank = min(q.x+7.3125,0.0)+max(q.x-7.3125,0.0);
    q.x += shoulder+9.0*farBank;
    return evalTerrace(q,0.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
