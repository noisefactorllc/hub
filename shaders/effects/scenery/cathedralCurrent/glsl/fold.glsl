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
uniform float pulse;
uniform float tide;
uniform float radiance;
uniform float sunlight;
uniform float coral;
uniform float particles;
uniform float focus;
out vec4 fragColor;

float hashCell(ivec2 p) {
    uint h = (uint(p.x)*1597334677u) ^ (uint(p.y)*3812015801u);
    h = (h ^ (h >> 16u))*2246822519u;
    h = (h ^ (h >> 13u))*3266489917u;
    return float(h ^ (h >> 16u))*2.32830643654e-10;
}

vec2 spin(vec2 p, float a) {
    return vec2(cos(a)*p.x-sin(a)*p.y,sin(a)*p.x+cos(a)*p.y);
}

float noise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    f = f*f*(vec2(3.0)-2.0*f);
    return mix(mix(hashCell(ivec2(i)),hashCell(ivec2(i+vec2(1.0,0.0))),f.x),
               mix(hashCell(ivec2(i+vec2(0.0,1.0))),hashCell(ivec2(i+vec2(1.0))),f.x),f.y);
}


float square(float a) {
    return a*a;
}

vec2 centered(vec2 pixel) {
    return (pixel-0.5*resolution)/resolution.y*max(1.0,1.16*resolution.y/resolution.x);
}

vec2 eyeShift() {
    return vec2(1.65*(travel-0.5),0.58*(altitude-0.5));
}

// Store cross-sections of each folded arm in the frame of the bell.
// A compressed side branches into a shorter secondary frill.
vec4 draw(vec2 pixel) {
    int col = int(pixel.x);
    float k = float(col / 3);
    float side = float(col % 3) - 1.0;
    float t = 6.28318530718 * fract(time);
    float y = (floor(pixel.y) - 3.0) * 0.054;
    float a = 2.39996323 * k;
    float phase = a - 0.41 * cos(t) + 0.43 * tide + 0.811 * sin(2.331 * y - 2.0 * t + 0.571 * a);
    float span = 1.98 + 0.58 * cos(a);
    float flare = smoothstep(-0.14, 0.36, y);
    float taper = 1.0 - smoothstep(0.62 * span, span, y);
    float dist = (0.075 + 0.325 * flare) * (1.20 - 0.22 * pulse);
    float bend = 0.21 * sin(3.113 * y - 2.0 * t + 0.371 * a) + 0.105 * cos(5.17 * y - t + a);
    vec2 core = vec2(sin(phase), cos(phase)) * dist;
    core += vec2(bend, -bend * 0.311) * flare;
    float g = 19.9 * y + 2.81 * sin(6.271 * y + a) + 3.0 * t;
    float fold = sin(g) + 0.37 * sin(3.0 * g + 5.0 * a);
    float ang = a + 7.19 * y + 1.71 * fold + t;
    vec2 normal = vec2(cos(ang), sin(ang));
    float rib = 0.34 + 0.66 * taper;
    float shift = (0.175 + 0.052 * fold) * side;
    float seed = hashCell(ivec2(floor(pixel)));
    core += normal * ((0.064 * fold + 0.036 * (seed - 0.5) + shift) * rib);
    float radius = (0.058 + 0.021 * seed + 0.011 * sin(2.0 * g)) * taper;
    radius *= (1.0 - 0.34 * abs(side)) * smoothstep(-0.171, -0.051, y);
    return vec4(core.x, y + 0.016 * sin(3.0 * g + side), core.y, radius);
}

void main() { fragColor = draw(gl_FragCoord.xy); }
