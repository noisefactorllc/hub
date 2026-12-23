#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float travel;
uniform float drift;
uniform float rapids;
uniform float maple;
uniform float mist;
uniform float sunbeams;
uniform float leaves;
uniform float warmth;
out vec4 fragColor;

float hash21(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h^(h>>16u))*2246822519u;
    h = (h^(h>>13u))*3266489917u;
    return float(h^(h>>16u))*2.32830643654e-10;
}

// Reuse one orientation and centre per stone throughout the gorge.
// The vector length encodes the long axis of the ellipsoid.
vec4 draw(vec2 pixel) {
    vec2 cell = floor(pixel)-vec2(48.0,0.0);
    if (cell.y>=44.0) { cell.y -= 44.0; }
    else if (cell.y>=13.0) { cell.y -= 13.0; }
    float a = hash21(ivec2(floor((cell+vec2(13.7,1.2))*vec2(71.0,83.0)+vec2(4.0,3.0))));
    float b = hash21(ivec2(floor((cell+vec2(1.21,3.96))*vec2(71.0,83.0)+vec2(4.0,3.0))));
    float c = hash21(ivec2(floor((cell+vec2(11.52,7.3))*vec2(71.0,83.0)+vec2(4.0,3.0))));
    vec2 axis = vec2(cos(5.5*c),sin(5.5*c))/(0.44+0.64*c);
    return vec4(a,b,axis);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
