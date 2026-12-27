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
uniform float revolve;
uniform float tide;
uniform float basalt;
uniform float rain;
uniform float patina;
uniform float ember;
uniform float storm;
out vec4 fragColor;

float tauTime() { return 6.28318530718*fract(time); }

vec4 draw(vec2 pixel) {
    float k = floor(pixel.y);
    float t = tauTime();
    float s = t+3.117*revolve;
    float heading = -0.419;
    float grade = 1.179;
    float r = 1.477-0.107*k;
    float height = 0.019+0.021*(1.0-step(0.5,k));
    float thickness = 0.031+0.059*(1.0-step(0.5,k));
    if (k==0.0) { r = 1.831; }
    if (k==1.0) { heading = -1.179+0.23*cos(s); grade = 0.417+0.197*sin(s); thickness = 0.061; }
    if (k==2.0) { heading = 0.733+0.271*sin(s); grade = 1.331+0.171*cos(s); }
    if (k==3.0) { heading = -0.79+0.519*sin(s); grade = -0.739+0.401*cos(s); }
    if (k==4.0) { heading = 0.39+0.41*cos(s); grade = 0.711+0.47*sin(2.0*s); }
    if (k==5.0) { heading = 0.617; grade = 0.459+0.341*cos(s); }
    if (k>=4.0) { thickness=0.011; height=0.009; }
    vec3 az = vec3(cos(heading),0.0,-sin(heading));
    vec3 axis = vec3(sin(heading)*cos(grade),sin(grade),cos(heading)*cos(grade));
    vec3 meridian = cross(axis,az);
    if (pixel.x<1.0) { return vec4(az,r); }
    if (pixel.x<2.0) { return vec4(meridian,thickness); }
    return vec4(axis,height);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
