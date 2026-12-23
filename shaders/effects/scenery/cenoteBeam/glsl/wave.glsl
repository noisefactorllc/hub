#version 300 es
// SPDX-FileCopyrightText: 2026 Noise Factor LLC
// SPDX-License-Identifier: MIT

precision highp float;
precision highp int;
uniform vec2 resolution;
uniform float time;
uniform float drift;
uniform float altitude;
uniform float sunbeam;
uniform float clarity;
uniform float caustics;
uniform float ripples;
uniform float foliage;
uniform float mist;
out vec4 fragColor;

float sq(float a) { return a*a; }

float phase() { return 6.28318530718*fract(time); }

// Directional gravity waves with sharpened crests. Differentiate the
// same heights used for intersection to recover the optical normal.
vec3 swell(vec2 p, vec2 count, float amp, float offset, float steep) {
    vec2 k = vec2(2.094395102,1.396263402)*count;
    float a = dot(p,k)+offset;
    float s = sin(a);
    float c = cos(a);
    return vec3(s+steep*(s*s-0.5),k*c*(1.0+2.0*steep*s))*amp;
}
vec4 draw(vec2 pixel) {
    vec2 p = (pixel-vec2(1.0))/128.0;
    float t = phase();
    vec3 a = swell(p,vec2(1.0,2.0),0.103,-t,0.137);
    a += swell(p,vec2(-1.0,3.0),0.063,2.0*t+0.37,0.117);
    a += swell(p,vec2(3.0,1.0),0.031,-2.0*t+1.89,0.146);
    a += swell(p,vec2(-2.0,7.0),0.017,3.0*t+0.21,0.088);
    a += swell(p,vec2(6.0,5.0),0.0097,-3.0*t-0.91,0.123);
    a += swell(p,vec2(-7.0,6.0),0.0068,-3.0*t-1.53,0.163);
    a += swell(p,vec2(4.0,13.0),0.0073,4.0*t+1.11,0.067);
    a += swell(p,vec2(11.0,-9.0),0.0048,4.0*t+0.89,0.082);
    a += swell(p,vec2(-17.0,11.0),0.002,-4.0*t+0.94,0.17);
    a += swell(p,vec2(13.0,29.0),0.00149,6.0*t-0.71,0.029);
    a += swell(p,vec2(29.0,38.0),0.000771,-7.0*t+1.319,0.051);
    a *= 0.027+0.071*ripples;
    return vec4(a,sq(a.y)+sq(a.z));
}

void main() { fragColor = draw(gl_FragCoord.xy); }
