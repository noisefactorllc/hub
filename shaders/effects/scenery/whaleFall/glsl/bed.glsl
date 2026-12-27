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
uniform float erosion;
uniform float vents;
uniform float current;
uniform float plumes;
uniform float sunlight;
uniform float focus;
uniform float snow;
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

float spine(float z) {
    return 3.931*cos(0.143*z+0.271)-2.031;
}
float trench(float z) {
    return -0.024*z+0.127*sin(1.237*z);
}

// An intertidal colony, indexed on a staggered and sheared lattice.
// The hinge lifts one end out of the sand. Keep each valve inside its cell.
vec4 valve(vec2 q) {
    vec2 pos = vec2(7.31*q.x+1.93*q.y,4.139*q.y-0.531*q.x);
    pos.x += 0.5*floor(pos.y);
    vec2 id = floor(pos);
    float seed = hashCell(ivec2(id));
    float s = hashCell(ivec2(id+vec2(31.0,171.0)));
    vec2 f = fract(pos)-vec2(0.5);
    float v = (f.y-0.047*(s-0.5))*2.13;
    float u = (f.x+0.103*v*(seed-0.5)+0.111*(s-0.5))/(0.247+0.121*seed+0.053*v);
    float h = max(0.0,1.0-u*u-v*v);
    return vec4(u,v,seed,sqrt(h)*(0.517+0.43*seed+0.237*v));
}

vec4 draw(vec2 pixel) {
    // The opposed depth grids meet at the near edge of the original bed.
    // Extend the outer columns progressively without shifting the inner samples.
    float row = pixel.y-768.0;
    float track = 2.0*exp(abs(row)*0.00489)-3.1;
    float z = track;
    if (row<0.0) { z = -track-2.2; }
    float col = pixel.x-640.0;
    float side = max(0.0,abs(col)-383.5);
    col += sign(col)*side*side/(261.0-side);
    float x = col*(0.0123+0.0041*track);
    vec2 q = vec2(x,z);
    float bed = fbm(q*1.169);
    float shelf = smoothstep(2.171,4.611,abs(x-spine(z)+0.111*z));
    float rubble = noise2(q*5.77);
    float grit = noise2(q*37.71);
    float rock = 0.847*sq(bed)+0.102*rubble+0.061*sq(grit);
    float stone = 1.0-smoothstep(0.131,0.452,abs(x-spine(z)));
    stone *= 1.0-smoothstep(4.55,8.13,-z);
    float h = trench(z)+0.105*(bed-0.5)+0.007*grit+0.034*rubble;
    h += (0.177+1.021*shelf)*(1.0-0.87*stone)*rock-0.117;
    float shoal = smoothstep(0.381,0.679,noise2(q*2.731))*(0.037+0.057*rubble);
    h += shoal*(1.0-stone);
    float ribField = abs(x-spine(z));
    float coast = abs(x+0.217*z-0.071);
    float bank = smoothstep(1.357,2.217,coast+0.437*(bed-0.51));
    float patchwork = noise2(q*1.97+vec2(17.1));
    float shoalZone = max(bank,0.971*smoothstep(0.371,0.87,ribField)*smoothstep(0.417,0.931,patchwork));
    float gathered = shoalZone*(1.0-smoothstep(5.41,8.31,z))*smoothstep(0.137,0.397,patchwork);
    gathered *= 1.0-smoothstep(9.91,15.37,-z);
    float ripples = sin(31.411*z+7.911*bed+1.91*x+2.7*sin(2.1*x+0.81*z));
    h += 0.017*ripples*(1.0-shoalZone);
    h += 0.161*bank*patchwork;
    if (gathered>0.001) {
        vec4 pod = valve(q);
        h += gathered*(0.121*pod.w+0.031*grit);
    }
    return vec4(h,rock+0.371*shoal,gathered,grit);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
