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
uniform float aurora;
uniform float biolum;
uniform float snow;
uniform float ripples;
uniform float stars;
out vec4 fragColor;

const float TAU = 6.28318530718;
const float PERIOD_Z = 24.0;

float sq(float x) { return x * x; }

ivec2 cell(vec2 p) { return ivec2(floor(p*vec2(71.0,83.0)+vec2(4.0,3.0))); }

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

float axisX(float z) {
    float a = TAU*z/24.0;
    return 0.49*sin(a-0.74)-0.24*cos(2.0*a+0.29);
}
vec3 kayak() {
    float z = PERIOD_Z*fract(travel);
    float t = TAU*fract(time);
    return vec3(0.57*axisX(z)+1.44*(drift-0.5)+0.12*sin(t),1.584+0.61*(altitude-0.5)+0.041*cos(2.0*t),z);
}
float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    return mix(mix(hash21(cell(i)), hash21(cell(i + vec2(1.0, 0.0))), u.x),
               mix(hash21(cell(i + vec2(0.0, 1.0))), hash21(cell(i + vec2(1.0, 1.0))), u.x), u.y);
}

// Slanting granite spurs cut into nested snow bowls. Sample the distant
// terrain in camera azimuth and range, storing four elevations per texel.
float ribs(vec2 q) {
    float a = 1.0-abs(2.0*noise2(q)-1.0);
    float b = 1.0-abs(2.0*noise2(q*2.23+vec2(1.35,1.69))-1.0);
    float c = 1.0-abs(2.0*noise2(q*4.83-vec2(7.86,5.12))-1.0);
    return 0.56*a*a+0.29*b*b+0.15*c*c;
}

float summit(vec2 p) {
    float x = p.x;
    float z = p.y;
    // Carve the glacial trough below a distant rounded saddle. Two
    // closer spurs meet the ice from opposite sides at different depths.
    float center = -1.57+1.23*sin(z*0.099);
    float floorY = 0.34+0.086*sq(x-center);
    float spur = x+12.31+0.217*(z-67.0);
    float spurZ = z-64.0+0.331*x;
    float left = 13.97-0.43*sqrt(sq(spurZ)+1.8)-0.473*sqrt(sq(spur)+3.7);
    float shelf = x-18.7-0.31*(z-85.0);
    float shelfZ = z-78.0-0.44*x;
    float right = 18.45-0.417*sqrt(sq(shelfZ)+3.93)-0.281*sqrt(sq(shelf)+4.79);
    right -= 0.219*sqrt(sq(shelf+0.54*shelfZ)+2.71);
    float walls = min(max(left,right),floorY);
    float passZ = z-104.19+0.17*x;
    float saddle = 10.51-0.34*sqrt(sq(passZ)+4.0)-0.16*sqrt(sq(x-1.51)+2.73);
    float rock = max(walls,saddle);
    float slope = smoothstep(33.0,59.0,z);
    vec2 q = vec2(x*0.131+0.011*z,0.104*z);
    float h = ribs(q);
    float f = ribs(q*vec2(2.01,1.17)+vec2(0.36*h));
    float height = max(0.0,rock)*(0.851+0.149*h)+0.756*h+0.67*f;
    float moraine = smoothstep(51.0,96.0,z)*(1.44+0.81*h);
    return -1.54+slope*(height+moraine);
}

vec4 draw(vec2 pixel) {
    float bearing = (pixel.x/992.0-0.5)*1.92;
    vec2 v = vec2(sin(bearing),cos(bearing));
    vec2 origin = vec2(kayak().x,0.57*cos(TAU*travel));
    float dist = 28.0+2.0*floor(pixel.y);
    return vec4(summit(origin+v*dist),summit(origin+v*(dist+0.5)),
                summit(origin+v*(dist+1.0)),summit(origin+v*(dist+1.5)));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
