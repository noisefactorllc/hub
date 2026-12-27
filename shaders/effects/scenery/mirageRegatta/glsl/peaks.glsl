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
uniform float wind;
uniform float spray;
uniform float daylight;
uniform float caustics;
uniform float breakers;
uniform float cloudsHigh;
uniform float focus;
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

float sat(float a) { return clamp(a,0.0,1.0); }
float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

// A volcanic island rises from an eroded saddle. The ridgelines and the
// small wooded shelves between them share the same light and cast shadows.
float cone(vec2 p, float w) {
    float r = length(p);
    float a = atan(p.y,p.x+0.000001);
    float flutes = 0.079*cos(a*7.0+r*33.1)+0.073*cos(a*13.0-r*11.3)+0.042*cos(a*29.0);
    float core = w*r*(1.0+flutes*smoothstep(0.0,0.027,r));
    return exp(-0.711*core-0.091*core*core);
}
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(408.0,201.0))/768.0;
    float f = fbm(p*8.41);
    float v = fbm(p*43.7);
    float jag = 1.0-abs(v*2.0-1.0);
    vec2 q = p+vec2(0.056*(f-0.5)+0.011*(v-0.5),0.0);
    float mainRidge = cone(q,3.713)*0.211;
    float a = cone(q-vec2(0.013,0.03),33.0)*0.163;
    float b = cone(q-vec2(-0.057,-0.026),22.1)*0.131;
    float c = cone(q-vec2(0.115,0.045),17.1)*0.116;
    float spur = cone(q-vec2(-0.129,-0.078),12.4)*0.119;
    float extra = cone(q-vec2(-0.231,0.079),8.71)*0.14;
    float tooth = cone(q-vec2(0.041,-0.011),57.0)*0.163;
    float toothB = cone(q-vec2(-0.027,0.017),43.1)*0.139;
    float slope = mainRidge+max(max(tooth,toothB),max(max(a,b),max(c,max(spur,extra))));
    float spine = 1.0-abs(2.0*f-1.0);
    float ledge = noise2(p*341.0);
    float h = slope*(0.801+0.219*spine+0.093*sq(jag))+0.006*ledge+0.019*(v-0.5);
    h -= 0.071+0.166*max(0.0,-p.y);
    return vec4(h,f,v,ledge);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
