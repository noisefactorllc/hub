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
uniform float veil;
uniform float motes;
uniform float focus;
uniform float curl;
uniform float pulse;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float tau() { return 6.28318530718*fract(time); }
float driftX(float z) {
    return 0.269*z-0.86*sin(0.386*z)-0.387*cos(0.877*z-0.47)-0.162;
}

// Each crown anchors a spiral of roots behind the ceiling, flares
// outward and trails into an individual gravity-drawn pendant.
vec4 draw(vec2 pixel) {
    float row = floor(pixel.y);
    float groupId = floor(row/48.0);
    float k = row-groupId*48.0;
    float t = tau();
    float rnd = hashCell(ivec2(vec2(row,89.0)));
    float key = hashCell(ivec2(vec2(row,59.0)));
    float r = sqrt((k+0.35)/48.0);
    float u = floor(pixel.x)/64.0;
    float angle = 2.3999632*k+1.41*groupId+0.32*rnd;
    float z = 5.312+max(groupId-2.0,0.0)*3.42;
    float x = driftX(z)+1.43*cos(groupId*2.73);
    if (groupId<0.5) { x = -2.55; z = 5.07; }
    if (groupId==1.0) { x = -1.33; z = 5.92; }
    if (groupId==2.0) { x = -4.321; z = 5.75; }
    if (groupId==3.0) { x = -0.254; }
    if (groupId==4.0) { x = 2.52; }
    if (groupId==5.0) { x = 3.78; }
    if (groupId==6.0) { x = 3.214; }
    float nearG = 1.0-smoothstep(1.0,2.0,groupId);
    float sway = 0.44+0.58*curl;
    float roll = 0.345*groupId+0.97*sin(t+0.65*groupId)+0.30*cos(2.0*t-0.74);
    float az = angle+0.66*sin(3.34*u+0.27*groupId)+0.18*sin(roll);
    float height = 0.373+1.26*rnd+0.893*r+0.105*sin(roll*2.0+key);
    height += 0.76*(1.0-nearG)+0.31*smoothstep(10.3,16.1,z);
    if (groupId==2.0) { height += 0.27+0.24*key; }
    if (groupId>=3.0) { height += 0.46*key; }
    float y = mix(6.11,height,u);
    float spread = 0.33+0.58*smoothstep(0.11,0.84,u);
    float root = smoothstep(0.06,0.37,u);
    float bend = (0.638*sin(7.64*u+roll+0.691)+0.083*sin(11.2*u-2.0*t-0.12))*(1.0-smoothstep(0.53,0.93,u));
    float extension = smoothstep(0.56,0.88,u);
    x += root*(sway*bend+0.891*spread*r*cos(az));
    x += 0.052*sin(9.80*u+angle+t)*u+extension*(0.13*key+0.216*cos(t+1.14*groupId));
    x += nearG*0.306*cos(1.48*y+0.22+0.5*sin(t))*(1.0-smoothstep(0.64,0.91,u));
    z += 0.512*r*sin(angle)+0.237*key+0.11*u*cos(2.0*t+key*4.0);
    return vec4(x,y,z,key);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
