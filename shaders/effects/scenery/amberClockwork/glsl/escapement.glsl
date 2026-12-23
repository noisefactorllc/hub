#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float gearTurn;
uniform float pendulum;
uniform float sunbeams;
uniform float dialGlow;
uniform float brass;
uniform float dust;
uniform float altitude;
out vec4 fragColor;

// The same train drives both side galleries. Store profile distances to
// the web, bearing and axle, with the cast relief in the last channel.
const float PI = 3.14159265359;
const float TAU = 6.28318530718;
float wrapMod(float x, float m) { return x-m*floor(x/m); }
vec4 gearCut(vec2 d, float rPitch, float teeth, float rot) {
    float r = length(d);
    float rim = rPitch*0.817;
    float hub = rPitch*0.237;
    float axle = max(0.085,rPitch*0.102);
    float rimD = r-rPitch;
    if (rimD>0.19) { return vec4(rimD-0.06,r-hub,r-axle,0.093); }
    float angle = atan(d.y,d.x+0.000001)-rot;
    float addendum = clamp(cos(angle*teeth)*2.12,-1.0,1.0)*0.043-0.001;
    float gap = (r-hub)/(rim-hub);
    float span = clamp(gap,0.0,1.0);
    float spokeA = abs(wrapMod(angle+PI/6.0,TAU/6.0)-PI/6.0);
    float spoke = spokeA*r;
    float width = (0.070-0.037*span+0.030*pow(abs(2.0*span-1.0),4.0))*rPitch;
    float hole = max(max(hub-r,r-rim),width-spoke);
    float web = max((rimD-addendum)*0.60,-hole);
    float ring = 1.0-smoothstep(0.013,0.022,abs(r-rim-0.032));
    float lip = 1.0-smoothstep(0.009,0.022,abs(r-rPitch+0.088));
    float shell = (1.0-smoothstep(0.009,0.019,abs(spoke-width+0.013)))*smoothstep(0.0,0.08,gap)*(1.0-smoothstep(0.86,1.0,gap));
    float bolt = length(vec2(abs(wrapMod(angle+PI/12.0,TAU/12.0)-PI/12.0)*r,r-rPitch*0.87));
    float cap = 1.0-smoothstep(0.015,0.033,bolt);
    float relief = 0.079+0.014*ring+0.009*lip+0.014*shell+0.026*cap;
    return vec4(web,r-hub*0.86,r-axle,relief);
}

vec4 draw(vec2 pixel) {
    vec2 zy = pixel/96.0-vec2(3.0,0.50);
    float phase = fract(gearTurn)*TAU;
    vec4 a = gearCut(zy-vec2(-0.58,1.48),1.44,36.0,phase+0.15);
    vec4 b = gearCut(zy-vec2(0.6588,3.2495),0.72,18.0,-2.0*phase+5.54706);
    vec4 c = gearCut(zy-vec2(-0.1227,4.1601),0.48,12.0,3.0*phase+0.25920);
    float h = a.w;
    if (b.x<a.x) { h = b.w; }
    if (c.x<min(a.x,b.x)) { h = c.w; }
    return vec4(min(a.xyz,min(b.xyz,c.xyz)),h);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
