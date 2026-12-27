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
uniform float aperture;
uniform float sway;
out vec4 fragColor;

uniform mat4 viewMatrix;
uniform float viewTanHalfFov;

// Apply the program view relative to the animated shot. Leave its original
// camera and lens arithmetic intact when the program view is at rest.
bool rigChanged() {
    return any(notEqual(viewMatrix[3].xyz, vec3(0.0, 0.0, -5.0))) ||
        any(notEqual(viewMatrix[0].xyz, vec3(1.0, 0.0, 0.0))) ||
        any(notEqual(viewMatrix[1].xyz, vec3(0.0, 1.0, 0.0))) ||
        any(notEqual(viewMatrix[2].xyz, vec3(0.0, 0.0, 1.0))) ||
        viewTanHalfFov != 0.5773502691896258;
}

float orchidView() {
    if (!rigChanged()) { return 0.0; }
    float displacement = length(viewMatrix[3].xyz+5.0*viewMatrix[2].xyz);
    float direction = length(viewMatrix[2].xyz-vec3(0.0,0.0,1.0));
    float roll = length(viewMatrix[0].xyz-vec3(1.0,0.0,0.0));
    float lens = abs(viewTanHalfFov/0.5773502691896258-1.0);
    return smoothstep(0.0,0.29,max(0.067*displacement,max(direction,0.66*roll)+lens));
}

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u)) * 2.32830643654e-10;
}

float sq(float a) { return a*a; }

float wrapMod(float x, float m) { return x-m*floor(x/m); }

float noise2Z(vec2 p, float repY) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    vec2 u = f * f * (vec2(3.0) - 2.0 * f);
    float y0 = wrapMod(i.y, repY);
    float y1 = wrapMod(i.y + 1.0, repY);
    return mix(
        mix(hashCell(ivec2(vec2(i.x, y0))), hashCell(ivec2(vec2(i.x + 1.0, y0))), u.x),
        mix(hashCell(ivec2(vec2(i.x, y1))), hashCell(ivec2(vec2(i.x + 1.0, y1))), u.x),
        u.y
    );
}

// Swell entering the reef steepens at the shoal. Store both surfaces for the same ray.
vec4 draw(vec2 pixel) {
    vec2 xz = (pixel-vec2(0.5))/12.0-vec2(18.0,0.0);
    float t = 6.28318530718*fract(time);
    float s = xz.y*0.130899694;
    float n = noise2Z(xz*vec2(0.891,0.75),36.0)-0.5;
    float grit = noise2Z(xz*vec2(2.41,2.0),96.0)-0.5;
    float low = noise2Z(xz*vec2(0.311,0.375),18.0)-0.5;
    float mask = xz.x+1.317+0.117*(xz.y-48.0*orchidView()*smoothstep(19.0,35.0,xz.y))+1.611*low;
    float shoal = smoothstep(0.11,3.713,mask);
    float sand = -0.011-0.069*shoal+0.057*n+0.019*grit+0.074*low;
    float wave = 27.0*s+0.553*xz.x+5.0*t+0.33*n+0.716*sin(3.0*s+t+0.73*xz.x);
    float second = 13.0*s+0.797*xz.x+3.0*t+1.359*low;
    float cap = 0.5+0.5*sin(wave+0.473*sin(wave));
    float tide = 0.019+0.016*cos(t)+0.021*shoal*(0.439*sin(second)+2.237*sq(sq(cap)));
    tide += 0.0053*sin(44.0*s-1.71*xz.x+7.0*t+0.83*n);
    tide += 0.005*grit+0.006*n+0.0091*low;
    return vec4(tide,sand,0.0,1.0);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
