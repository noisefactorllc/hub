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
uniform float sunbeams;
uniform float caustics;
uniform float coral;
uniform float clarity;
uniform float surface;
out vec4 fragColor;

float sq(float a) { return a*a; }

float phase() { return 6.28318530718*fract(time); }

// Directional gravity waves with sharpened crests. Differentiate the
// same heights used for intersection to recover the optical normal.
vec3 swell(vec2 p, vec2 count, float amp, float offset, float steep) {
    vec2 k = vec2(1.047197551,0.698131701)*count;
    float a = dot(p,k)+offset;
    float s = sin(a);
    float c = cos(a);
    return vec3(s+steep*(s*s-0.5),k*c*(1.0+2.0*steep*s))*amp;
}
vec4 draw(vec2 pixel) {
    vec2 p = (pixel - vec2(1.0)) / 64.0;
    float t = phase();
    vec3 a = swell(p, vec2(1.0, 2.0), 0.108, -t, 0.165);
    a += swell(p, vec2(-1.0, 3.0), 0.068, 2.0 * t + 0.37, 0.148);
    a += swell(p, vec2(3.0, 1.0), 0.036, -2.0 * t + 1.89, 0.172);
    a += swell(p, vec2(-2.0, 7.0), 0.022, 3.0 * t + 0.21, 0.125);
    a += swell(p, vec2(6.0, 5.0), 0.0135, -3.0 * t - 0.91, 0.155);
    a += swell(p, vec2(-7.0, 6.0), 0.0098, -3.0 * t - 1.53, 0.178);
    a += swell(p, vec2(4.0, 13.0), 0.0092, 4.0 * t + 1.11, 0.105);
    a += swell(p, vec2(11.0, -9.0), 0.0064, 4.0 * t + 0.89, 0.120);
    a += swell(p, vec2(-17.0, 11.0), 0.0032, -4.0 * t + 0.94, 0.185);
    a *= 0.48 + 0.82 * surface;
    return vec4(a, sq(a.y) + sq(a.z));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
