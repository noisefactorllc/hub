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
uniform float azure;
uniform float dunes;
uniform float breach;
uniform float lift;
uniform float gilt;
uniform float sunburst;
uniform float spindrift;
uniform float focus;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }
vec2 turn(vec2 p, float a) {
    return p*cos(a)+vec2(-p.y,p.x)*sin(a);
}

float lap() { return 6.28318530718*fract(time); }
float wrap(float z) { return z-64.0*floor(z/64.0); }

vec3 daylight() {
    return normalize(vec3(0.817+0.134*sin(lap()),0.553+0.023*cos(lap()),1.0));
}
float gauss(float d) { return exp(-d*d); }

// Position the five wheel-thrown rims along a closed route. A moving
// coordinate frame keeps the same vessel visible until it passes behind.
vec4 kettle(float i) {
    float t = lap();
    float x = 1.11*sin(i*4.51)+0.47*cos(i*6.78);
    float y = -0.191-0.41*lift*(0.5-0.5*sin(t+i));
    float z = 6.43+12.8*i+1.456*sin(4.01*i);
    float r = 4.97+0.724*cos(4.53*i)+0.24*sin(t+i);
    if (i == 0.0) { x = -0.262; r = 5.69; y = 0.081; z = 5.46; }
    if (i == 1.0) { z = 15.18; r = 5.871; x = -0.873; y -= 0.371; }
    if (i == 2.0) { z = 29.73; y -= 0.56; x = 0.631; r += 0.461; }
    if (i == 3.0) { r += 0.527; y -= 0.93; x = -1.371; }
    return vec4(x,y,z,r);
}
vec4 band(float i) {
    float t = lap();
    float w = 1.412+0.358*cos(8.5*i);
    float halfZ = 0.453+0.121*sin(9.27*i);
    float yaw = 0.308*cos(3.07*i+0.35)+0.076*sin(t+2.91*i);
    float lean = 0.154*cos(4.41*i)+0.085*lift*sin(2.0*t+3.33*i);
    if (i == 1.0) { yaw = 0.591; lean = -0.318; w = 1.761; }
    if (i == 2.0) { yaw = -0.31; lean = 0.213; w *= 0.71; }
    if (i == 3.0) { yaw = -0.328; lean = 0.32; }
    return vec4(w,halfZ,yaw,lean);
}
float rupture(float i) {
    if (i == 1.0) { return 0.339+0.184*sin(lap()+0.2); }
    if (i == 2.0) { return -1.21+0.081*cos(lap()*2.0); }
    return 0.671*cos(3.89*i)-0.182*sin(7.2*i)+0.172*sin(lap()*2.0+2.55*i);
}
float aperture(float i) {
    if (i == 1.0) { return 0.251+0.211*breach; }
    if (i == 3.0) { return 0.431+0.204*breach; }
    if (i == 4.0) { return 0.24+0.26*breach; }
    return 0.097+0.246*breach+0.063*sin(3.0*lap()+1.123*i);
}
vec3 toArc(vec3 p, vec4 frame) {
    vec2 a = turn(p.xz,frame.z);
    return vec3(a.x,turn(vec2(p.y,a.y),frame.w));
}

float tileNoise(vec2 p, float count) {
    vec2 q = vec2(p.x,p.y*count/64.0);
    vec2 i = floor(q);
    vec2 u = fract(q);
    u = u*u*(vec2(3.0)-2.0*u);
    float j = i.y-count*floor(i.y/count);
    float k = j+1.0-count*floor((j+1.0)/count);
    return mix(mix(hashCell(ivec2(vec2(i.x,j))),hashCell(ivec2(vec2(i.x+1.0,j))),u.x),
               mix(hashCell(ivec2(vec2(i.x,k))),hashCell(ivec2(vec2(i.x+1.0,k))),u.x),u.y);
}

float ergs(vec2 p) {
    float crosswind = tileNoise(vec2(0.146*p.x,p.y),6.0);
    float u = p.y*0.09817477;
    float bank = smoothstep(2.21,10.91,abs(p.x)+1.93*crosswind);
    float dune = 0.5+0.5*sin(0.854*p.x+4.0*u+4.11*crosswind);
    float drift = tileNoise(vec2(0.436*p.x,p.y),22.0);
    float ridge = tileNoise(vec2(0.23*p.x,p.y),11.0);
    float trough = 2.83*sin(3.0*u+0.51)+0.811*cos(5.0*u+0.31);
    float distanceToTrail = abs(p.x-trough);
    float field = smoothstep(0.39,4.73,distanceToTrail);
    float h = 0.249*(drift-0.34)+0.39*(crosswind-0.53);
    h += (0.37+0.73*dunes)*field*(0.121+0.23*ridge+0.207*dune);
    h += bank*(0.36+1.23*dunes)*(0.145+0.947*sq(dune)+0.692*crosswind);
    h += 0.023*sin(3.561*p.x+12.0*u+4.2*drift);
    return h;
}

vec4 draw(vec2 pixel) {
    float z = pixel.y/14.0;
    float x = (pixel.x-384.0)/17.0;
    float h = ergs(vec2(x,z));
    float drift = tileNoise(vec2(x*2.413,z),118.0);
    float crumb = tileNoise(vec2(x*7.31,z),375.0);
    float shelf = tileNoise(vec2(0.99*x,z),29.0);
    float strand = 7.37*x+0.09817477*z*117.0+3.1*drift+11.31*shelf+9.7*sin(0.33*x+0.09817477*z*3.0);
    h += 0.044*(drift-0.5)+0.017*(crumb-0.5);
    h += 0.0091*(sin(strand)+0.237*cos(2.0*strand+0.57))*(0.711+0.29*crumb);
    vec3 p = vec3(x,h,z);
    vec3 sun = daylight();
    float shade = 0.0;
    for (int j = 0; j < 5; j++) {
        float i = float(j);
        vec4 arc = kettle(i);
        float rz = wrap(arc.z-z+5.0)-5.0;
        if (rz > 19.0) { continue; }
        vec4 frame = band(i);
        vec3 o = toArc(vec3(x-arc.x,h-arc.y,-rz),frame);
        vec3 rd = toArc(sun,frame);
        float d = -o.z/rd.z;
        vec2 q = o.xy+rd.xy*d;
        float r = length(q);
        vec2 pole = vec2(sin(rupture(i)),cos(rupture(i)));
        float cut = dot(q,pole)-r*cos(aperture(i));
        float rim = max(r-arc.w,arc.w-frame.x-r);
        float occ = max(max(cut*3.1,rim),-d);
        float blur = 0.051+0.017*max(d,0.0);
        float penumbra = 1.0-smoothstep(-blur,blur,occ);
        shade = max(shade,penumbra);
        float nearRim = length(toArc(vec3(x-arc.x,h-arc.y,-rz),frame).xy);
        float base = max(nearRim-arc.w,arc.w-frame.x-nearRim);
        float border = length(max(vec2(base,abs(o.z)-frame.y),vec2(0.0)));
        shade = max(shade,0.89*gauss(border*3.6));
    }
    return vec4(h,shade,drift,crumb);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
